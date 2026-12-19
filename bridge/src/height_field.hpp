// The height part of godot/core/biome_map.gd, in C++: the same sums in the same
// order, in doubles, so that it gives the same heights bit for bit
// (godot/tests/height_field_test.gd checks it). biome_map.gd stays the truth;
// this is only faster, for drawing the ground (about 40 microseconds a height
// in GDScript).
//
// configure() once, then height() and heights() only read: they may be called
// from several threads at once.
#pragma once

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/packed_int64_array.hpp>

#include <array>
#include <cstdint>
#include <vector>

namespace space {

class HeightField : public godot::RefCounted {
    GDCLASS(HeightField, godot::RefCounted)

public:
    static constexpr int FIELDS = 11;  // height, weather, cold, range, ridge, hill, crater, volcano, region, canyon, mesa
    static constexpr int MOST_OCTAVES = 10;  // salts for each field
    static constexpr int WORLD = 20;         // values configure() takes, below
    static constexpr int VOLCANO_VALUES = 6;  // numbers for each volcano

    // `salts`: FIELDS x MOST_OCTAVES, as BiomeMap.FIELDS orders them. `world`:
    // radius, land, lowest, highest, sea, mountains' height, ranges, ridges,
    // hills' height, hills' size, then the craters' largest, smallest, share,
    // wear and turn (BiomeMap._crater_values()), then the badlands' regions,
    // depth, width, mesas and spread (_badland_values()). `volcanoes`: VOLCANO_VALUES
    // each, as BiomeMap._volcanoes. False, and nothing set, if a size is wrong.
    bool configure(const godot::PackedInt64Array &salts, const godot::PackedFloat64Array &world,
            const godot::PackedFloat64Array &volcanoes);
    // The height (m) in a direction, layers finer than `detail` (m) faded out.
    double height(double ux, double uy, double uz, double detail) const;
    // Many at once: `directions` x, y, z by x, y, z; `details` one for each.
    godot::PackedFloat64Array heights(const godot::PackedFloat64Array &directions,
            const godot::PackedFloat64Array &details) const;

protected:
    static void _bind_methods();

private:
    // A volcano's dome (m), lava and hills, as BiomeMap._volcano().
    struct Volcano {
        double dome = 0.0;
        double lava = 0.0;
        double hills = 0.0;
    };

    // Canyon country, as BiomeMap._badlands().
    struct Badlands {
        double region = 0.0;
        double cut = 0.0;
        double mesa = 0.0;
    };

    Badlands badlands(double ux, double uy, double uz, double inland, double detail) const;
    Volcano volcano(double ux, double uy, double uz, double detail) const;
    double unit_height(double ux, double uy, double uz, double detail) const;
    double mountains(double ux, double uy, double uz, double detail) const;
    double hills(double ux, double uy, double uz, double detail) const;
    double craters(double ux, double uy, double uz, double detail) const;
    double layers(double px, double py, double pz, int octaves, double size, double detail, int field) const;
    double ridges(double px, double py, double pz, int octaves, double size, double detail) const;

    bool configured = false;
    std::array<uint32_t, FIELDS * MOST_OCTAVES> salt{};
    double radius = 0.0;
    double land = 1.0;
    double lowest = 0.0;
    double highest = 0.0;
    double sea = 0.0;
    double mountain_height = 0.0;
    double ranges = 1.0;
    double ridge_spacing = 1.0;
    double hill_height = 0.0;
    double hill_size = 1.0;
    double crater_largest = 0.0;
    double crater_smallest = 1.0;
    double crater_share = 0.0;
    double crater_wear = 0.0;
    double crater_turn = 1.0;
    double badland_regions = 0.0;
    double canyon_depth = 0.0;
    double canyon_width = 1.0;
    double mesa_height = 0.0;
    double mesa_spread = 1.0;
    std::vector<double> volcano_list;  // VOLCANO_VALUES each
};

} // namespace space
