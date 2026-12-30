# Length in cm of one unit of the normalized coordinates in which the shapes are defined
const TUBES_SCALE_CM = 10.0

"""
    create_tubes_phantom(nx::Int, ny::Int, nz::Int; kwargs...)
    create_tubes_phantom(nx::Int, ny::Int, axis::Symbol; kwargs...)

Generate a tubes phantom. When invoked with three dimensions, a 3D volume is returned; when invoked with an axis symbol, a 2D slice is produced. In both modes the `ti` keyword accepts either a single `TubesIntensities` or a vector of intensities to render a stack of frames. With [`TubesMask`](@ref) in place of the intensities, the result is a mask.

# Arguments
- `nx::Int`: Number of voxels in the x direction
- `ny::Int`: Number of voxels in the y direction
- `nz::Int`: Number of voxels in the z direction (only for volume mode)
- `axis::Symbol`: Slice orientation. With `volume = create_tubes_phantom(nx, ny, nz)`, an `:axial` slice corresponds to `volume[:, :, k]`, a `:coronal` slice to `volume[:, j, :]`, and a `:sagittal` slice to `volume[i, :, :]`.

# Keyword Arguments
- `fov::Tuple{Real,Real,Real}`: Field of view in cm for volume mode (default: (10.0, 10.0, 10.0))
- `fov::Tuple{Real,Real}`: Field of view in cm for slice mode (default: (10.0, 10.0))
- `slice_position::Real`: Position along the perpendicular axis in cm (default: 0.0, slice mode only)
- `tg::TubesGeometry`: Geometry parameters (default: TubesGeometry())
- `ti::Union{TubesIntensities, Vector{<:TubesIntensities}}`: Either a single intensity set or a collection of intensity sets to produce multiple frames (default: TubesIntensities())
- `eltype::Type`: Element type for the phantom array (default: Float32). Masks always have the element type `Bool`.
- `supersample::Integer`: Sample points per voxel along each spatial (volume mode) or in-plane
  (slice mode) dimension (default: 1). Each voxel holds the mean of `supersample^D` point samples
  spread evenly over the voxel (area sampling), which reduces the aliasing of the rasterized
  phantom in k-space. Rendering takes `supersample^D` times as long. Not available for mask
  phantoms.

# Returns
An `Array{eltype}` of size `(nx, ny, nz)`, or `(nx, ny)` for a slice. With a vector of intensities, the frames are an additional last dimension, also if the vector has a single element. The result is a `BitArray` for masks.

# Examples
```julia
phantom3d = create_tubes_phantom(128, 128, 128)
phantom_stack = create_tubes_phantom(128, 128, 128; ti=[TubesIntensities(), TubesIntensities(tube_fillings=[0.2])])
phantom_axial = create_tubes_phantom(128, 128, :axial; slice_position=2.0)
phantom_axial_stack = create_tubes_phantom(128, 128, :axial; ti=[TubesIntensities(), TubesIntensities(tube_fillings=[0.8])])
```
"""
function create_tubes_phantom(
        nx::Int, ny::Int, nz::Int;
        fov = (10.0, 10.0, 10.0),
        tg::TubesGeometry = TubesGeometry(),
        ti::Union{TubesIntensities, Vector{<:TubesIntensities}} = TubesIntensities(),
        eltype::Type{T} = Float32,
        supersample::Integer = 1
    ) where {T}
    fov_cm = check_grid((nx, ny, nz), fov)
    check_tubes(tg, ti)
    check_supersample_eltype(supersample, has_mask(ti), T)
    phantom = render_supersampled(supersample, Val(3)) do offset
        ti isa Vector || return _render_tubes_volume(nx, ny, nz, offset, _tubes_eltype(ti, T); fov = fov_cm, tg, ti)
        E = _tubes_eltype(ti, T)
        result = Array{E, 4}(undef, nx, ny, nz, length(ti))
        for (idx, intensity) in enumerate(ti)
            result[:, :, :, idx] = _render_tubes_volume(nx, ny, nz, offset, E; fov = fov_cm, tg, ti = intensity)
        end
        return result
    end
    return to_bitarray_if_mask(phantom, ti)
end

function create_tubes_phantom(
        nx::Int, ny::Int, axis::Symbol;
        fov = (10.0, 10.0),
        slice_position::Real = 0.0,
        tg::TubesGeometry = TubesGeometry(),
        ti::Union{TubesIntensities, Vector{<:TubesIntensities}} = TubesIntensities(),
        eltype::Type{T} = Float32,
        supersample::Integer = 1
    ) where {T}
    fov_cm = check_grid((nx, ny), fov)
    check_slice_position(slice_position)
    check_tubes(tg, ti)
    check_supersample_eltype(supersample, has_mask(ti), T)
    phantom = render_supersampled(supersample, Val(2)) do offset
        ti isa Vector || return _render_tubes_slice(nx, ny, offset, _tubes_eltype(ti, T); fov = fov_cm, slice_position, tg, ti, axis)
        E = _tubes_eltype(ti, T)
        result = Array{E, 3}(undef, nx, ny, length(ti))
        for (idx, intensity) in enumerate(ti)
            result[:, :, idx] = _render_tubes_slice(nx, ny, offset, E; fov = fov_cm, slice_position, tg, ti = intensity, axis)
        end
        return result
    end
    return to_bitarray_if_mask(phantom, ti)
end

function check_tubes(tg::TubesGeometry, ti::TubesIntensities)
    isempty(ti.tube_fillings) && throw(ArgumentError("tube_fillings must have at least one element"))
    tube_sizes(tg, length(ti.tube_fillings))
    return nothing
end

function check_tubes(tg::TubesGeometry, tis::Vector)
    isempty(tis) && throw(ArgumentError("the vector of intensities is empty"))
    foreach(ti -> check_tubes(tg, ti), tis)
    return nothing
end

const TubesMasks = Union{TubesIntensities{Bool}, Vector{TubesIntensities{Bool}}}

has_mask(ti::TubesIntensities) = ti isa TubesIntensities{Bool}
has_mask(tis::Vector) = any(has_mask, tis)

_tubes_eltype(::TubesMasks, ::Type{T}) where {T} = Bool
_tubes_eltype(_, ::Type{T}) where {T} = T

to_bitarray_if_mask(phantom, ::TubesMasks) = BitArray(phantom)
to_bitarray_if_mask(phantom, ::Union{TubesIntensities, Vector{<:TubesIntensities}}) = phantom

function _render_tubes_volume(nx, ny, nz, offset, ::Type{T}; fov, tg, ti) where {T}
    ax_x = voxel_axis(nx, fov[1], offset[1]) ./ TUBES_SCALE_CM
    ax_y = voxel_axis(ny, fov[2], offset[2]) ./ TUBES_SCALE_CM
    ax_z = voxel_axis(nz, fov[3], offset[3]) ./ TUBES_SCALE_CM
    phantom = zeros(T, nx, ny, nz)
    ctx = DrawContext3D(phantom, ax_x, ax_y, ax_z)
    draw_tubes_shapes!(ctx, tg, ti)
    return phantom
end

function _render_tubes_slice(nx, ny, offset, ::Type{T}; fov, slice_position, tg, ti, axis) where {T}
    # Use explicit if/elseif with literal Val symbols so JET can infer Val{:axial} etc.
    kw = (; fov, slice_position, tg, ti)
    if axis === :axial
        return _render_tubes_slice_impl(nx, ny, Val(:axial), offset, T; kw...)
    elseif axis === :coronal
        return _render_tubes_slice_impl(nx, ny, Val(:coronal), offset, T; kw...)
    elseif axis === :sagittal
        return _render_tubes_slice_impl(nx, ny, Val(:sagittal), offset, T; kw...)
    else
        throw(ArgumentError("axis must be :axial, :coronal, or :sagittal"))
    end
end

function _render_tubes_slice_impl(nx, ny, ::Val{A}, offset, ::Type{T}; fov, slice_position, tg, ti) where {A, T}
    ax_1 = voxel_axis(nx, fov[1], offset[1]) ./ TUBES_SCALE_CM
    ax_2 = voxel_axis(ny, fov[2], offset[2]) ./ TUBES_SCALE_CM
    slice_pos_norm = slice_position / TUBES_SCALE_CM
    phantom = zeros(T, nx, ny)
    # A is a compile-time constant here — DrawContext2D{A} is fully typed.
    ctx = DrawContext2D{A}(phantom, ax_1, ax_2, slice_pos_norm)
    draw_tubes_shapes!(ctx, tg, ti)
    return phantom
end
