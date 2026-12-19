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
constexpr int CRATER_FIELD = 6;
constexpr double CRATER_SMALLEST = 0.125;  // craters, as biome_map.gd's
constexpr double CRATER_LARGEST = 0.25;
constexpr double CRATER_SHELL = 0.125;
constexpr double CRATER_FADE = 0.25;
constexpr double CRATER_REACH = 1.5;
constexpr double CRATER_DEPTH = 0.2;
constexpr double CRATER_RIM = 0.04;
constexpr double CRATER_FLOOR = 0.6;
constexpr double CRATER_PEAK = 0.5;
constexpr uint32_t CRATER_MIX = 0x68E31DA4u;
constexpr int VOLCANO_FIELD = 7;
constexpr double VOLCANO_FOOT = 0.15;  // volcanoes, as biome_map.gd's
constexpr double VOLCANO_TOP = 0.13;
constexpr double VOLCANO_SUNK = 0.14;
constexpr double VOLCANO_WALL = 0.25;
constexpr double VOLCANO_CLIFF = 0.04;
constexpr double VOLCANO_REACH = 1.3;
constexpr double VOLCANO_HILLS = 0.8;
constexpr double VOLCANO_ROUGH = 0.08;
constexpr int VOLCANO_OCTAVES = 3;
constexpr double VOLCANO_FAR = 1.75;
constexpr int REGION_FIELD = 8;
constexpr int CANYON_FIELD = 9;
constexpr int MESA_FIELD = 10;
constexpr double REGION_FROM = 0.25;  // canyons and mesas, as biome_map.gd's
constexpr double REGION_FULL = 0.55;
constexpr double CANYON_SPAN = 8.0;
constexpr double CANYON_HALF = 0.06;
constexpr int CANYON_OCTAVES = 5;
constexpr double CANYON_FLOOR = 0.35;
constexpr double STRATA = 4.0;
constexpr double STRATA_SLOPE = 0.5;
constexpr double CANYON_STEP = 0.08;
constexpr double CANYON_DEEPEST = 0.8;
constexpr int MESA_OCTAVES = 4;
constexpr double MESA_FROM = 0.4;
constexpr double MESA_SIDE = 0.09;
constexpr double MESA_SHARE = 0.25;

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

// lowbias32, as biome_map.gd's _mix().
uint32_t mix(uint32_t h) {
    h ^= h >> 16;
    h *= 0x7FEB352Du;
    h ^= h >> 15;
    h *= 0x846CA68Bu;
    h ^= h >> 16;
    return h;
}

// A crater's height, as biome_map.gd's _crater().
double crater(double s, double diameter, double turn, double kept) {
    double depth = CRATER_DEPTH * diameter;
    double rim = CRATER_RIM * diameter;
    double flat = 0.0;
    double peak = 0.0;
    if (diameter > turn) {
        double x = diameter / turn;
        depth = CRATER_DEPTH * turn * std::sqrt(std::sqrt(std::sqrt(x)));
        rim = CRATER_RIM / CRATER_DEPTH * depth;
        flat = CRATER_FLOOR * (1.0 - 1.0 / x);
        peak = CRATER_PEAK * depth * (1.0 - 1.0 / x);
    }
    depth *= kept;
    rim *= kept;
    peak *= kept;
    if (s >= CRATER_REACH) {
        return 0.0;
    }
    if (s >= 1.0) {
        double t = (s - 1.0) / (CRATER_REACH - 1.0);
        return rim * (1.0 - t * t * (3.0 - 2.0 * t));
    }
    if (s > flat) {
        double t = (s - flat) / (1.0 - flat);
        return -depth + (depth + rim) * (t * t);
    }
    double h = -depth;
    if (peak > 0.0) {
        double w = s / (0.5 * flat);
        double bump = 1.0 - w * w;
        if (bump > 0.0) {
            h += peak * (bump * bump);
        }
    }
    return h;
}

// One layer of rock, as biome_map.gd's _step_up().
double step_up(double t) {
    return STRATA_SLOPE * t + (1.0 - STRATA_SLOPE) * smoothstep(0.5, 1.0, t);
}

// How far down a canyon is, as biome_map.gd's _canyon().
double canyon(double q, double steps) {
    if (q >= 1.0) {
        return 0.0;
    }
    if (q <= CANYON_FLOOR) {
        return 1.0;
    }
    double t = (q - CANYON_FLOOR) / (1.0 - CANYON_FLOOR);
    double x = t * STRATA;
    double step = std::floor(x);
    step = step < STRATA - 1.0 ? step : STRATA - 1.0;
    double stepped = (step + step_up(x - step)) / STRATA;
    return 1.0 - (t + steps * (stepped - t));
}

// A volcano's height, 1 at its rim, as biome_map.gd's _dome().
double dome(double s, double cliff) {
    if (s >= 1.0) {
        return 0.0;
    }
    double t = (1.0 - s) / (1.0 - VOLCANO_TOP);
    t = t < 1.0 ? t : 1.0;
    double h = (1.0 - cliff) * (t * t * (1.0 + VOLCANO_FOOT) / (t + VOLCANO_FOOT))
            + cliff * (1.0 - smoothstep(1.0 - VOLCANO_CLIFF, 1.0, s));
    if (s < VOLCANO_TOP) {
        double flat = VOLCANO_TOP * (1.0 - VOLCANO_WALL);
        double w = clamp((s - flat) / (VOLCANO_TOP - flat), 0.0, 1.0);
        h -= VOLCANO_SUNK * (1.0 - w * w);
    }
    return h;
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

bool HeightField::configure(const godot::PackedInt64Array &salts, const godot::PackedFloat64Array &world,
        const godot::PackedFloat64Array &volcanoes) {
    if (salts.size() != FIELDS * MOST_OCTAVES || world.size() != WORLD || volcanoes.size() % VOLCANO_VALUES != 0) {
        godot::UtilityFunctions::push_error("HeightField: wrong number of salts, world or volcano values");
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
    crater_largest = world[10];
    crater_smallest = world[11];
    crater_share = world[12];
    crater_wear = world[13];
    crater_turn = world[14];
    badland_regions = world[15];
    canyon_depth = world[16];
    canyon_width = world[17];
    mesa_height = world[18];
    mesa_spread = world[19];
    volcano_list.assign(volcanoes.ptr(), volcanoes.ptr() + volcanoes.size());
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
    Volcano v = volcano(ux, uy, uz, detail);
    Badlands b;
    if (v.lava < 1.0) {
        b = badlands(ux, uy, uz, inland, detail);
    }
    double hilly = (inland + (1.0 - inland) * v.hills) * (1.0 - CANYON_DEEPEST * (1.0 - v.lava) * b.region * b.cut);
    if (hilly > 0.0) {
        h += hilly * hills(ux, uy, uz, detail);
    }
    if (v.lava < 1.0) {
        double left = craters(ux, uy, uz, detail);
        if (inland > 0.0 && b.region < 1.0) {
            left += inland * (1.0 - b.region) * mountains(ux, uy, uz, detail);
        }
        if (b.region > 0.0) {
            double most = CANYON_DEEPEST * raised * highest;
            left += b.region * (mesa_height * b.mesa
                    - b.cut * (canyon_depth * most / std::sqrt(canyon_depth * canyon_depth + most * most)));
        }
        h += (1.0 - v.lava) * left;
    }
    return h + v.dome;
}

HeightField::Badlands HeightField::badlands(double ux, double uy, double uz, double inland, double detail) const {
    Badlands out;
    if (inland <= 0.0 || badland_regions <= 0.0) {
        return out;
    }
    double r = radius / badland_regions;
    out.region = inland * smoothstep(REGION_FROM, REGION_FULL, CONTRAST * layers(ux * r, uy * r, uz * r, RANGE_OCTAVES,
            badland_regions, detail, REGION_FIELD));
    if (out.region <= 0.0) {
        return out;
    }
    double share = share_of(canyon_width, detail);
    if (share > 0.0) {
        double span = CANYON_SPAN * canyon_width;
        double k = radius / span;
        double q = std::fabs(layers(ux * k, uy * k, uz * k, CANYON_OCTAVES, span, detail, CANYON_FIELD)) / CANYON_HALF;
        out.cut = share * canyon(q, share_of(CANYON_STEP * canyon_width, detail));
    }
    share = share_of(MESA_SHARE * mesa_spread, detail);
    if (share > 0.0 && mesa_height > 0.0) {
        double k = radius / mesa_spread;
        double t = clamp((CONTRAST * layers(ux * k, uy * k, uz * k, MESA_OCTAVES, mesa_spread, detail, MESA_FIELD)
                - MESA_FROM) / MESA_SIDE, 0.0, 1.0);
        out.mesa = share * step_up(t) * (1.0 - out.cut);
    }
    return out;
}

HeightField::Volcano HeightField::volcano(double ux, double uy, double uz, double detail) const {
    Volcano out;
    for (size_t at = 0; at < volcano_list.size(); at += VOLCANO_VALUES) {
        const double *v = volcano_list.data() + at;
        double dx = ux - v[0];
        double dy = uy - v[1];
        double dz = uz - v[2];
        double reach = v[3];
        double s = std::sqrt(dx * dx + dy * dy + dz * dz) * radius / reach;
        if (s >= VOLCANO_FAR) {
            continue;
        }
        double size = 0.5 * reach;
        double k = radius / size;
        s *= 1.0 + VOLCANO_ROUGH * layers(ux * k, uy * k, uz * k, VOLCANO_OCTAVES, size, detail, VOLCANO_FIELD);
        out.dome = v[4] * dome(s, v[5]);
        out.lava = 1.0 - smoothstep(1.0, VOLCANO_REACH, s);
        out.hills = 1.0 - smoothstep(VOLCANO_HILLS, 1.0, s);
        return out;
    }
    return out;
}

double HeightField::craters(double ux, double uy, double uz, double detail) const {
    if (crater_largest <= 0.0) {
        return 0.0;
    }
    double cell = 2.0 * crater_largest;
    double total = 0.0;
    for (int layer = 0; layer < MOST_OCTAVES; layer++) {
        if (0.5 * cell < crater_smallest) {
            break;
        }
        double share = share_of(0.5 * cell, detail);
        if (share <= 0.0) {
            break;
        }
        double rho = radius / cell;
        double px = ux * rho;
        double py = uy * rho;
        double pz = uz * rho;
        int64_t bx = static_cast<int64_t>(std::floor(px - 0.5));
        int64_t by = static_cast<int64_t>(std::floor(py - 0.5));
        int64_t bz = static_cast<int64_t>(std::floor(pz - 0.5));
        double high = 0.0;
        double low = 0.0;
        for (int k = 0; k < 8; k++) {
            int64_t ix = bx + (k & 1);
            int64_t iy = by + ((k >> 1) & 1);
            int64_t iz = bz + ((k >> 2) & 1);
            uint32_t h = mix(salt[CRATER_FIELD * MOST_OCTAVES + layer] ^ (static_cast<uint32_t>(ix) * PRIME_X)
                    ^ (static_cast<uint32_t>(iy) * PRIME_Y) ^ (static_cast<uint32_t>(iz) * PRIME_Z));
            if (static_cast<double>(h & 0xFFFFu) >= crater_share * 65536.0) {
                continue;
            }
            uint32_t hx = mix(h ^ CRATER_MIX);
            uint32_t hy = mix(hx ^ CRATER_MIX);
            uint32_t hz = mix(hy ^ CRATER_MIX);
            double cx = static_cast<double>(ix) + static_cast<double>(hx) / 4294967296.0;
            double cy = static_cast<double>(iy) + static_cast<double>(hy) / 4294967296.0;
            double cz = static_cast<double>(iz) + static_cast<double>(hz) / 4294967296.0;
            double centre = std::sqrt(cx * cx + cy * cy + cz * cz);
            if (std::fabs(centre - rho) > CRATER_SHELL) {
                continue;
            }
            double onto = rho / centre;
            double dx = px - cx * onto;
            double dy = py - cy * onto;
            double dz = pz - cz * onto;
            double size = CRATER_SMALLEST + (CRATER_LARGEST - CRATER_SMALLEST)
                    * (static_cast<double>((h >> 16) & 0xFFFFu) / 65536.0);
            double s = std::sqrt(dx * dx + dy * dy + dz * dz) / size;
            if (s >= CRATER_REACH) {
                continue;
            }
            double kept = 1.0 - crater_wear * (static_cast<double>(mix(hz ^ CRATER_MIX)) / 4294967296.0);
            double fade = (CRATER_SHELL - std::fabs(centre - rho)) / (CRATER_FADE * CRATER_SHELL);
            if (fade < 1.0) {
                kept *= fade;
            }
            double here = crater(s, 2.0 * size * cell, crater_turn, kept);
            high = high > here ? high : here;
            low = low < here ? low : here;
        }
        total += share * (high + low);
        cell *= 0.5;
    }
    return total;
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
    godot::ClassDB::bind_method(godot::D_METHOD("configure", "salts", "world", "volcanoes"), &HeightField::configure);
    godot::ClassDB::bind_method(godot::D_METHOD("height", "ux", "uy", "uz", "detail"), &HeightField::height);
    godot::ClassDB::bind_method(godot::D_METHOD("heights", "directions", "details"), &HeightField::heights);
}

} // namespace space
