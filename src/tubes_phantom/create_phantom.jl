# Length in cm of one unit of the normalized coordinates in which the shapes are defined
const TUBES_SCALE_CM = 10.0

"""
    create_tubes_phantom(nx::Int, ny::Int, nz::Int; kwargs...)
    create_tubes_phantom(nx::Int, ny::Int, axis::Symbol; kwargs...)

Generate a tubes phantom. When invoked with three dimensions, a 3D volume is returned; when invoked with an axis symbol, a 2D slice is produced. In both modes the `intensities` keyword accepts either a single `TubesIntensities` or a vector of intensities to render a stack of frames. With [`TubesMask`](@ref) in place of the intensities, the result is a mask.

# Arguments
- `nx::Int`: Number of voxels in the x direction
- `ny::Int`: Number of voxels in the y direction
- `nz::Int`: Number of voxels in the z direction (only for volume mode)
- `axis::Symbol`: Slice orientation. With `volume = create_tubes_phantom(nx, ny, nz)`, an `:axial` slice corresponds to `volume[:, :, k]`, a `:coronal` slice to `volume[:, j, :]`, and a `:sagittal` slice to `volume[i, :, :]`.

# Keyword Arguments
- `fov::Tuple{Real,Real,Real}`: Field of view in cm for volume mode (default: (10.0, 10.0, 10.0))
- `fov::Tuple{Real,Real}`: Field of view in cm for slice mode (default: (10.0, 10.0))
- `slice_position::Real`: Position along the perpendicular axis in cm (default: 0.0, slice mode only)
- `geometry::TubesGeometry`: Geometry parameters (default: TubesGeometry())
- `intensities::Union{TubesIntensities, AbstractVector{<:TubesIntensities}}`: Either a single intensity set or a collection of intensity sets to produce multiple frames (default: TubesIntensities())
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
phantom_stack = create_tubes_phantom(128, 128, 128; intensities=[TubesIntensities(), TubesIntensities(tube_fillings=[0.2])])
phantom_axial = create_tubes_phantom(128, 128, :axial; slice_position=2.0)
phantom_axial_stack = create_tubes_phantom(128, 128, :axial; intensities=[TubesIntensities(), TubesIntensities(tube_fillings=[0.8])])
```
"""
function create_tubes_phantom(
        nx::Int, ny::Int, nz::Int;
        fov = (10.0, 10.0, 10.0),
        geometry::TubesGeometry = TubesGeometry(),
        intensities::Union{TubesIntensities, AbstractVector{<:TubesIntensities}} = TubesIntensities(),
        eltype::Type{T} = Float32,
        supersample::Integer = 1
    ) where {T}
    fov_cm = check_grid((nx, ny, nz), fov)
    check_tubes(geometry, intensities, T)
    check_supersample_eltype(supersample, has_mask(intensities), T)
    phantom = render_supersampled(supersample, Val(3)) do offset
        intensities isa AbstractVector || return _render_tubes_volume(nx, ny, nz, offset, phantom_eltype(intensities, T); fov = fov_cm, geometry, intensities)
        E = phantom_eltype(intensities, T)
        result = Array{E, 4}(undef, nx, ny, nz, length(intensities))
        for (idx, intensity) in enumerate(intensities)
            result[:, :, :, idx] = _render_tubes_volume(nx, ny, nz, offset, E; fov = fov_cm, geometry, intensities = intensity)
        end
        return result
    end
    return to_bitarray_if_mask(phantom, intensities)
end

function create_tubes_phantom(
        nx::Int, ny::Int, axis::Symbol;
        fov = (10.0, 10.0),
        slice_position::Real = 0.0,
        geometry::TubesGeometry = TubesGeometry(),
        intensities::Union{TubesIntensities, AbstractVector{<:TubesIntensities}} = TubesIntensities(),
        eltype::Type{T} = Float32,
        supersample::Integer = 1
    ) where {T}
    fov_cm = check_grid((nx, ny), fov)
    check_slice_position(slice_position)
    check_tubes(geometry, intensities, T)
    check_supersample_eltype(supersample, has_mask(intensities), T)
    phantom = render_supersampled(supersample, Val(2)) do offset
        intensities isa AbstractVector || return _render_tubes_slice(nx, ny, offset, phantom_eltype(intensities, T); fov = fov_cm, slice_position, geometry, intensities, axis)
        E = phantom_eltype(intensities, T)
        result = Array{E, 3}(undef, nx, ny, length(intensities))
        for (idx, intensity) in enumerate(intensities)
            result[:, :, idx] = _render_tubes_slice(nx, ny, offset, E; fov = fov_cm, slice_position, geometry, intensities = intensity, axis)
        end
        return result
    end
    return to_bitarray_if_mask(phantom, intensities)
end

function check_tubes(geometry::TubesGeometry, intensities::TubesIntensities, ::Type{T}) where {T}
    tube_sizes(geometry, length(intensities.tube_fillings))
    check_eltype((intensities.outer_cylinder, intensities.tube_wall), T)
    check_eltype(intensities.tube_fillings, T)
    return nothing
end

function check_tubes(geometry::TubesGeometry, intensities::AbstractVector, ::Type{T}) where {T}
    isempty(intensities) && throw(ArgumentError("the vector of intensities is empty"))
    foreach(frame -> check_tubes(geometry, frame, T), intensities)
    return nothing
end

function _render_tubes_volume(nx, ny, nz, offset, ::Type{T}; fov, geometry, intensities) where {T}
    ax_x = voxel_axis(nx, fov[1], offset[1]) ./ TUBES_SCALE_CM
    ax_y = voxel_axis(ny, fov[2], offset[2]) ./ TUBES_SCALE_CM
    ax_z = voxel_axis(nz, fov[3], offset[3]) ./ TUBES_SCALE_CM
    phantom = zeros(T, nx, ny, nz)
    ctx = DrawContext3D(phantom, ax_x, ax_y, ax_z)
    draw_tubes_shapes!(ctx, geometry, intensities)
    return phantom
end

function _render_tubes_slice(nx, ny, offset, ::Type{T}; fov, slice_position, geometry, intensities, axis) where {T}
    # Use explicit if/elseif with literal Val symbols so JET can infer Val{:axial} etc.
    kw = (; fov, slice_position, geometry, intensities)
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

function _render_tubes_slice_impl(nx, ny, ::Val{A}, offset, ::Type{T}; fov, slice_position, geometry, intensities) where {A, T}
    ax_1 = voxel_axis(nx, fov[1], offset[1]) ./ TUBES_SCALE_CM
    ax_2 = voxel_axis(ny, fov[2], offset[2]) ./ TUBES_SCALE_CM
    slice_pos_norm = slice_position / TUBES_SCALE_CM
    phantom = zeros(T, nx, ny)
    # A is a compile-time constant here — DrawContext2D{A} is fully typed.
    ctx = DrawContext2D{A}(phantom, ax_1, ax_2, slice_pos_norm)
    draw_tubes_shapes!(ctx, geometry, intensities)
    return phantom
end
