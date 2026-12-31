"""
    TubesGeometry(; outer_radius=0.4, outer_height=0.8, tubes_height_fraction=0.9, tube_wall_thickness=0.02, gap_fraction=0.3)

Geometry parameters for the tubes phantom. A length of 1 corresponds to 10 cm, so the default outer cylinder has a
radius of 4 cm and a height of 8 cm. The lengths do not depend on the field of view.

# Fields
- `outer_radius::Float64`: Radius of the outer cylinder
- `outer_height::Float64`: Height of the outer cylinder
- `tubes_height_fraction::Float64`: Height of the tubes including their walls, as a fraction of `outer_height`
- `tube_wall_thickness::Float64`: Thickness of the tube walls, on the side and at both ends of the tubes
- `gap_fraction::Float64`: Gap between neighboring tubes, as a fraction of the radius that the tubes would have without gaps

The tubes are as large as the outer cylinder and the gaps allow. The walls take their space from the inside of the
tubes. A single tube is in the center of the outer cylinder, and `gap_fraction / 2` of the radius separates it from
the surface.

An `ArgumentError` is thrown if `outer_radius` or `outer_height` is not positive, `tubes_height_fraction` is not in the range
from 0 (exclusive) to 1, or the wall thickness or the gap is negative. Walls that leave no room inside the tubes are an
error when the phantom is created, because this depends on the number of tubes.
"""
Base.@kwdef struct TubesGeometry
    outer_radius::Float64 = 0.4
    outer_height::Float64 = 0.8
    tubes_height_fraction::Float64 = 0.9
    tube_wall_thickness::Float64 = 0.02
    gap_fraction::Float64 = 0.3
    TubesGeometry(args...) = check_parameters(new(args...))
end

function check_parameters(tg::TubesGeometry)
    isfinite(tg.outer_radius) && tg.outer_radius > 0 && isfinite(tg.outer_height) && tg.outer_height > 0 ||
        throw(ArgumentError("outer_radius and outer_height must be positive and finite"))
    0 < tg.tubes_height_fraction <= 1 || throw(ArgumentError("tubes_height_fraction must be positive and at most 1"))
    tg.tube_wall_thickness >= 0 && tg.gap_fraction >= 0 ||
        throw(ArgumentError("tube_wall_thickness and gap_fraction must not be negative"))
    return tg
end

# Sizes of the tubes, and the distance of their axes from the axis of the outer cylinder.
function tube_sizes(tg::TubesGeometry, n_tubes::Int)
    R = tg.outer_radius
    # Circles of radius r touch the outer cylinder and their neighbors. A single tube has no neighbors.
    r = n_tubes == 1 ? R : R * sin(π / n_tubes) / (1.0 + sin(π / n_tubes))
    outer_radius = r * (1 - tg.gap_fraction / 2)
    outer_height = tg.outer_height * tg.tubes_height_fraction
    inner_radius = outer_radius - tg.tube_wall_thickness
    inner_height = outer_height - 2 * tg.tube_wall_thickness
    inner_radius > 0 && inner_height > 0 || throw(
        ArgumentError("tube_wall_thickness leaves no room inside the tubes; use thinner walls, smaller gaps, fewer tubes, or a larger outer cylinder")
    )
    return (; center_distance = R - r, outer_radius, outer_height, inner_radius, inner_height)
end

"""
Draw all tube shapes onto `ctx`.  The outer cylinder is drawn first, then each
tube's wall + filling pair is drawn.
"""
function draw_tubes_shapes!(ctx, tg::TubesGeometry, ti::TubesIntensities)
    n_tubes = length(ti.tube_fillings)
    tube = tube_sizes(tg, n_tubes)

    # Outer cylinder
    draw_shape!(ctx, CylinderZ(0.0, 0.0, 0.0, tg.outer_radius, tg.outer_height, ti.outer_cylinder))

    # Individual tubes (wall + filling)
    for i in 1:n_tubes
        angle = 2π * (i - 1) / n_tubes
        cx = tube.center_distance * cos(angle)
        cy = tube.center_distance * sin(angle)
        draw_shape!(ctx, CylinderZ(cx, cy, 0.0, tube.outer_radius, tube.outer_height, ti.tube_wall))
        draw_shape!(ctx, CylinderZ(cx, cy, 0.0, tube.inner_radius, tube.inner_height, ti.tube_fillings[i]))
    end
    return nothing
end
