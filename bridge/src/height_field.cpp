#include "height_field.hpp"

#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/utility_functions.hpp>

#include <cmath>

namespace space {

namespace {

// As in biome_map.gd.
constexpr int HEIGHT_OCTAVES = 7;
constexpr int RANGE_OCTAVES = 3;
constexpr int RIDGE_OCTAVES = 9;
constexpr int HILL_OCTAVES = 10;
constexpr double RIDGE_MEAN = 0.565;
constexpr double RIDGE_ROUND = 0.08;  // as biome_map.gd
constexpr double INLAND = 0.3;
constexpr double RANGE_FROM = 0.2;
constexpr double RANGE_FULL = 0.6;
constexpr double CONTRAST = 1.7;
constexpr double GRADIENT = 1.49;
constexpr double TURN_XX = 4.0 / 30.0;  // the turn between octaves, as biome_map.gd's TURN
constexpr double TURN_XY = -20.0 / 30.0;
constexpr double TURN_XZ = 22.0 / 30.0;
constexpr double TURN_YX = 28.0 / 30.0;
constexpr double TURN_YY = 10.0 / 30.0;
constexpr double TURN_YZ = 4.0 / 30.0;
constexpr double TURN_ZX = -10.0 / 30.0;
constexpr double TURN_ZY = 20.0 / 30.0;
constexpr double TURN_ZZ = 20.0 / 30.0;
constexpr uint32_t PRIME_X = 73856093u;
constexpr uint32_t PRIME_Y = 19349663u;
constexpr uint32_t PRIME_Z = 83492791u;
constexpr int HEIGHT_FIELD = 0;
constexpr int RANGE_FIELD = 3;
constexpr int RIDGE_FIELD = 4;
constexpr int HILL_FIELD = 5;

// As Godot's own, which GDScript calls.
double clamp(double value, double low, double high) {
    return value < low ? low : (value > high ? high : value);
}

double lerp(double from, double to, double weight) {
    return from + (to - from) * weight;
}

double smoothstep(double from, double to, double s) {
    // Godot first checks for equal edges; ours never are.
    double t = clamp((s - from) / (to - from), 0.0, 1.0);
    return t * t * (3.0 - 2.0 * t);
}

// A corner's slope at the offset (x, y, z) from it, as biome_map.gd's
// _slope(): lowbias32 of h, whose 32-bit products wrap as the masks there make
// them, then one of Perlin's twelve edge directions from its last four bits.
double slope(uint32_t h, double x, double y, double z) {
    h ^= h >> 16;
    h *= 0x7FEB352Du;
    h ^= h >> 15;
    h *= 0x846CA68Bu;
    h ^= h >> 16;
    uint32_t g = h & 15u;
    double u = g < 8u ? x : y;
    double v = g < 4u ? y : (g == 12u || g == 14u ? x : z);
    return ((g & 1u) ? -u : u) + ((g & 2u) ? -v : v);
}

// Gradient noise, as biome_map.gd's _gradient().
double gradient(double px, double py, double pz, uint32_t salt) {
    double fx_floor = std::floor(px);
    double fy_floor = std::floor(py);
    double fz_floor = std::floor(pz);
    int64_t ix = static_cast<int64_t>(fx_floor);
    int64_t iy = static_cast<int64_t>(fy_floor);
    int64_t iz = static_cast<int64_t>(fz_floor);
    // GDScript subtracts the int, turned back into a double.
    double fx = px - static_cast<double>(ix);
    double fy = py - static_cast<double>(iy);
    double fz = pz - static_cast<double>(iz);
    double sx = fx * fx * fx * (fx * (fx * 6.0 - 15.0) + 10.0);
    double sy = fy * fy * fy * (fy * (fy * 6.0 - 15.0) + 10.0);
    double sz = fz * fz * fz * (fz * (fz * 6.0 - 15.0) + 10.0);
    uint32_t x0 = static_cast<uint32_t>(ix) * PRIME_X;
    uint32_t x1 = x0 + PRIME_X;
    uint32_t y0 = static_cast<uint32_t>(iy) * PRIME_Y;
    uint32_t y1 = y0 + PRIME_Y;
    uint32_t z0 = static_cast<uint32_t>(iz) * PRIME_Z;
    uint32_t z1 = z0 + PRIME_Z;
    double gx = fx - 1.0;
    double gy = fy - 1.0;
    double gz = fz - 1.0;
    double c0 = slope(salt ^ x0 ^ y0 ^ z0, fx, fy, fz);
    double c1 = slope(salt ^ x1 ^ y0 ^ z0, gx, fy, fz);
    double c2 = slope(salt ^ x0 ^ y1 ^ z0, fx, gy, fz);
    double c3 = slope(salt ^ x1 ^ y1 ^ z0, gx, gy, fz);
    double c4 = slope(salt ^ x0 ^ y0 ^ z1, fx, fy, gz);
    double c5 = slope(salt ^ x1 ^ y0 ^ z1, gx, fy, gz);
    double c6 = slope(salt ^ x0 ^ y1 ^ z1, fx, gy, gz);
    double c7 = slope(salt ^ x1 ^ y1 ^ z1, gx, gy, gz);
    double a = lerp(c0, c1, sx);
    double b = lerp(c2, c3, sx);
    double c = lerp(c4, c5, sx);
    double d = lerp(c6, c7, sx);
    return lerp(lerp(a, b, sy), lerp(c, d, sy), sz) * GRADIENT;
}

// Twice as fine and turned, as biome_map.gd: the products in the same order.
void turn(double &px, double &py, double &pz) {
    double nx = (TURN_XX * px + TURN_XY * py + TURN_XZ * pz) * 2.0;
    double ny = (TURN_YX * px + TURN_YY * py + TURN_YZ * pz) * 2.0;
    pz = (TURN_ZX * px + TURN_ZY * py + TURN_ZZ * pz) * 2.0;
    px = nx;
    py = ny;
}

// As biome_map.gd's _share(): how much a layer `size` m across counts.
double share_of(double size, double detail) {
    if (detail <= 0.0) {
        return 1.0;
    }
    return clamp(2.0 * size / detail - 1.0, 0.0, 1.0);
}

} // namespace

bool HeightField::configure(const godot::PackedInt64Array &salts, const godot::PackedFloat64Array &world) {
    if (salts.size() != FIELDS * MOST_OCTAVES || world.size() != WORLD) {
        godot::UtilityFunctions::push_error("HeightField: wrong number of salts or world values");
        return false;
    }
    for (int i = 0; i < FIELDS * MOST_OCTAVES; i++) {
        salt[i] = static_cast<uint32_t>(salts[i] & 0xFFFFFFFF);
    }
    radius = world[0];
    land = world[1];
    lowest = world[2];
    highest = world[3];
    sea = world[4];
    mountain_height = world[5];
    ranges = world[6];
    ridge_spacing = world[7];
    hill_height = world[8];
    hill_size = world[9];
    configured = true;
    return true;
}

double HeightField::height(double ux, double uy, double uz, double detail) const {
    double length = std::sqrt(ux * ux + uy * uy + uz * uz);
    if (!configured || length == 0.0 || !std::isfinite(length)) {
        return 0.0;
    }
    return unit_height(ux / length, uy / length, uz / length, detail);
}

godot::PackedFloat64Array HeightField::heights(const godot::PackedFloat64Array &directions,
        const godot::PackedFloat64Array &details) const {
    godot::PackedFloat64Array out;
    int64_t count = directions.size() / 3;
    if (details.size() != count || directions.size() != 3 * count) {
        godot::UtilityFunctions::push_error("HeightField: one detail for each direction");
        return out;
    }
    out.resize(count);
    const double *d = directions.ptr();
    const double *detail = details.ptr();
    double *h = out.ptrw();
    for (int64_t i = 0; i < count; i++) {
        h[i] = height(d[3 * i], d[3 * i + 1], d[3 * i + 2], detail[i]);
    }
    return out;
}

double HeightField::unit_height(double ux, double uy, double uz, double detail) const {
    double k = radius / land;
    double raised = clamp(CONTRAST * layers(ux * k, uy * k, uz * k, HEIGHT_OCTAVES, land, detail, HEIGHT_FIELD)
            + sea, -1.0, 1.0);
    double h = raised * (raised >= 0.0 ? highest : -lowest);
    double inland = smoothstep(0.0, INLAND, raised);
    if (inland > 0.0) {
        h += inland * (mountains(ux, uy, uz, detail) + hills(ux, uy, uz, detail));
    }
    return h;
}

double HeightField::mountains(double ux, double uy, double uz, double detail) const {
    if (mountain_height <= 0.0) {
        return 0.0;
    }
    double r = radius / ranges;
    double strength = smoothstep(RANGE_FROM, RANGE_FULL, CONTRAST * layers(ux * r, uy * r, uz * r, RANGE_OCTAVES,
            ranges, detail, RANGE_FIELD));
    if (strength <= 0.0) {
        return 0.0;
    }
    double k = radius / ridge_spacing;
    double ridge = ridges(ux * k, uy * k, uz * k, RIDGE_OCTAVES, ridge_spacing, detail);
    // Squared by a product, as biome_map.gd: pow() may differ by a last digit.
    return mountain_height * strength * (ridge * ridge);
}

double HeightField::hills(double ux, double uy, double uz, double detail) const {
    if (hill_height <= 0.0) {
        return 0.0;
    }
    double k = radius / hill_size;
    return hill_height * layers(ux * k, uy * k, uz * k, HILL_OCTAVES, hill_size, detail, HILL_FIELD);
}

double HeightField::layers(double px, double py, double pz, int octaves, double size, double detail,
        int field) const {
    double total = 0.0;
    double strength = 1.0;
    double all = 0.0;
    for (int octave = 0; octave < octaves; octave++) {
        all += strength;
        strength *= 0.5;
    }
    strength = 1.0;
    for (int octave = 0; octave < octaves; octave++) {
        double share = octave == 0 ? 1.0 : share_of(size, detail);
        if (share <= 0.0) {
            break;
        }
        total += share * strength * gradient(px + octave * 31.7, py - octave * 17.3, pz + octave * 11.1,
                salt[field * MOST_OCTAVES + octave]);
        strength *= 0.5;
        size *= 0.5;
        turn(px, py, pz);
    }
    return total / all;
}

double HeightField::ridges(double px, double py, double pz, int octaves, double size, double detail) const {
    double total = 0.0;
    double all = 0.0;
    double strength = 1.0;
    double weight = 1.0;
    double span = std::sqrt(1.0 + RIDGE_ROUND * RIDGE_ROUND) - RIDGE_ROUND;
    for (int octave = 0; octave < octaves; octave++) {
        double n = RIDGE_MEAN;
        double share = octave == 0 ? 1.0 : share_of(size, detail);
        if (share > 0.0) {
            double v = gradient(px + octave * 31.7, py - octave * 17.3, pz + octave * 11.1,
                    salt[RIDGE_FIELD * MOST_OCTAVES + octave]);
            // Crests rounded, and not below 0, as biome_map.gd's.
            double m = 1.0 - (std::sqrt(v * v + RIDGE_ROUND * RIDGE_ROUND) - RIDGE_ROUND) / span;
            m = m > 0.0 ? m : 0.0;
            n = RIDGE_MEAN + share * (m * m - RIDGE_MEAN);
            turn(px, py, pz);
        }
        size *= 0.5;
        total += strength * weight * n;
        all += strength;
        weight = n * (2.0 - n);
        strength *= 0.5;
    }
    return total / all;
}

void HeightField::_bind_methods() {
    godot::ClassDB::bind_method(godot::D_METHOD("configure", "salts", "world"), &HeightField::configure);
    godot::ClassDB::bind_method(godot::D_METHOD("height", "ux", "uy", "uz", "detail"), &HeightField::height);
    godot::ClassDB::bind_method(godot::D_METHOD("heights", "directions", "details"), &HeightField::heights);
}

} // namespace space
