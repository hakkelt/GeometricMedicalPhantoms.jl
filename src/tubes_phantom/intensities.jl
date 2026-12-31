"""
    TubesIntensities

Intensity parameters for the tubes phantom.

# Fields
- `outer_cylinder`: Intensity of the outer cylinder (default: 0.25)
- `tube_wall`: Intensity of tube walls (default: 0.0)
- `tube_fillings`: Intensities for tube fillings (default: [0.1, 0.3, 0.5, 0.7, 0.9, 1.0])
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
    TubesMask(; kwargs...)

Create a boolean mask for the tubes phantom. No part is selected by default.

The number of tubes is the length of `tube_fillings`. A mask matches a phantom only if both have the same number of
tubes.

# Example
```julia
mask = TubesMask(tube_fillings=[false, true, false, false, false, false])  # the second of six tubes
```
"""
function TubesMask(; kwargs...)
    check_part_names(TubesIntensities, keys(kwargs))
    return TubesIntensities{Bool}(; kwargs...)
end
