# Length in cm of one unit of the normalized coordinates in which the shapes are defined
const TUBES_SCALE_CM = 10.0

"""
    create_tubes_phantom(nx, ny, nz; fov=(10, 10, 10), geometry=TubesGeometry(), intensities=TubesIntensities(), eltype=Float32, supersample=1)
    create_tubes_phantom(nx, ny, axis; fov=(10, 10), slice_position=0.0, geometry=TubesGeometry(), intensities=TubesIntensities(), eltype=Float32, supersample=1)

Generate a phantom of tubes inside a cylinder along the z axis, or a 2D slice of it.

# Arguments
- `nx`, `ny`, `nz`: Numbers of voxels along x, y and z. For a slice, `nx` and `ny` are the sizes of the image.
- `axis::Symbol`: Orientation of the slice. The dimensions of the image are (x, y) for `:axial`, (x, z) for `:coronal` and
  (y, z) for `:sagittal`.

# Keywords
- `fov`: Field of view in cm along each dimension of the volume or slice, a tuple or a vector
- `slice_position::Real`: Position of the slice in cm along the axis perpendicular to it: z for `:axial`, y for `:coronal` and
  x for `:sagittal`. Only for slices.
- `geometry::TubesGeometry`: Size of the cylinder and the tubes, see [`TubesGeometry`](@ref)
- `intensities`: [`TubesIntensities`](@ref), whose number of fillings determines the number of tubes, a selection of parts
  created by [`TubesMask`](@ref), or a vector of either to render several frames
- `eltype`: Element type of the array, such as `Float64` or `ComplexF32`. Masks always have the element type `Bool`.
- `supersample::Integer`: Sample points per voxel along each dimension of the volume or slice. Each voxel holds the mean of the samples,
  spread evenly over the voxel, instead of a single sample at its center. Voxels at the edges then get partial-volume
  values, and the k-space of the phantom has less aliasing. A slice is averaged only in its plane. Rendering takes
  `supersample^2` (slice) or `supersample^3` (volume) times as long. Not available for masks and integer element types.

# Returns
An `Array{eltype}` of size `(nx, ny, nz)`, or `(nx, ny)` for a slice. With a vector of intensities, the frames are an
additional last dimension, also if the vector has a single element. With masks, the result is a `BitArray`.

An `ArgumentError` is thrown for invalid arguments, and if `eltype` cannot hold the intensities, such as an integer type
with the default values.

# Example
```jldoctest
julia> using GeometricMedicalPhantoms

julia> size(create_tubes_phantom(64, 64, 64))
(64, 64, 64)

julia> frames = [TubesIntensities(tube_fillings = c .* [0.2, 0.4, 0.6]) for c in (1.0, 0.8, 0.6, 0.4)];

julia> size(create_tubes_phantom(64, 64, :axial; slice_position = 2.0, intensities = frames))
(64, 64, 4)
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
    check_intensities(intensities, supersample, T)
    check_tubes(geometry, intensities)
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
    check_intensities(intensities, supersample, T)
    check_tubes(geometry, intensities)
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

function check_tubes(geometry::TubesGeometry, intensities::TubesIntensities)
    tube_sizes(geometry, length(intensities.tube_fillings))
    return nothing
end

check_tubes(geometry::TubesGeometry, intensities::AbstractVector) =
    foreach(frame -> check_tubes(geometry, frame), intensities)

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
