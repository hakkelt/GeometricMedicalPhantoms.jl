"""
    TubesIntensities(; outer_cylinder=0.25, tube_wall=0.0, tube_fillings=[0.1, 0.3, 0.5, 0.7, 0.9, 1.0])
    TubesIntensities(outer_cylinder, tube_wall, tube_fillings)

Intensities of the tubes phantom. The length of `tube_fillings` determines the number of tubes. With values of type `Bool`,
the object is a mask, see [`TubesMask`](@ref).

# Fields
- `outer_cylinder`: Intensity of the outer cylinder around the tubes
- `tube_wall`: Intensity of the tube walls
- `tube_fillings`: Vector with the intensity of the filling of every tube, at least one. The center of the first tube is on
  the positive x axis, and the others follow from there toward the positive y axis.
"""
Base.@kwdef struct TubesIntensities{T <: Number}
    outer_cylinder::T = 0.25
    tube_wall::T = 0.0
    tube_fillings::Vector{T} = [0.1, 0.3, 0.5, 0.7, 0.9, 1.0]
    function TubesIntensities{T}(outer_cylinder, tube_wall, tube_fillings) where {T <: Number}
        isempty(tube_fillings) && throw(ArgumentError("tube_fillings must have at least one element"))
        return new{T}(outer_cylinder, tube_wall, collect(tube_fillings))
    end
end

function TubesIntensities(outer_cylinder::Number, tube_wall::Number, tube_fillings::AbstractVector{<:Number})
    T = promote_type(typeof(outer_cylinder), typeof(tube_wall), eltype(tube_fillings))
    return TubesIntensities{T}(outer_cylinder, tube_wall, tube_fillings)
end

# The default methods compare the vector by identity.
Base.:(==)(a::TubesIntensities, b::TubesIntensities) =
    a.outer_cylinder == b.outer_cylinder && a.tube_wall == b.tube_wall && a.tube_fillings == b.tube_fillings
Base.isequal(a::TubesIntensities, b::TubesIntensities) =
    isequal(a.outer_cylinder, b.outer_cylinder) && isequal(a.tube_wall, b.tube_wall) && isequal(a.tube_fillings, b.tube_fillings)
Base.hash(ti::TubesIntensities, h::UInt) =
    hash(ti.tube_fillings, hash(ti.tube_wall, hash(ti.outer_cylinder, hash(:TubesIntensities, h))))

TubesIntensities{Bool}(; outer_cylinder = false, tube_wall = false, tube_fillings = fill(false, 6)) =
    TubesIntensities{Bool}(outer_cylinder, tube_wall, tube_fillings)

"""
    TubesMask(; outer_cylinder=false, tube_wall=false, tube_fillings=fill(false, 6))

Select parts of the tubes phantom. No part is selected by default. With the result in place of the intensities,
[`create_tubes_phantom`](@ref) returns a mask that is `true` in the selected parts.

The number of tubes is the length of `tube_fillings`. A mask matches a phantom only if both have the same number of
tubes.

# Example
```julia
second_tube = TubesMask(tube_fillings = [false, true, false, false, false, false])
mask = create_tubes_phantom(128, 128, 128; intensities = second_tube)
```
"""
function TubesMask(; kwargs...)
    check_part_names(TubesIntensities, keys(kwargs))
    return TubesIntensities{Bool}(; kwargs...)
end
