# Length in cm of one unit of the normalized coordinates in which the shapes are defined
const SHEPP_LOGAN_SCALE_CM = 8

"""
    create_shepp_logan_phantom(nx, ny, nz; fov=(20, 20, 20), intensities=CTSheppLoganIntensities(), eltype=Float32, supersample=1)
    create_shepp_logan_phantom(nx, ny, axis; fov=(20, 20), slice_position=0.0, intensities=CTSheppLoganIntensities(), eltype=Float32, supersample=1)

Generate the 3D Shepp-Logan phantom, or a 2D slice of it.

The size of the head does not depend on the field of view. It is 11.0 cm wide along x, 14.7 cm along y and 14.4 cm along z,
and its center is at z = 2 cm. The axial slice at position 0 is the original 2D phantom.

# Arguments
- `nx`, `ny`, `nz`: Numbers of voxels along x, y and z. For a slice, `nx` and `ny` are the sizes of the image.
- `axis::Symbol`: Orientation of the slice. The dimensions of the image are (x, y) for `:axial`, (x, z) for `:coronal` and
  (y, z) for `:sagittal`.

# Keywords
- `fov`: Field of view in cm along each dimension of the volume or slice, a tuple or a vector
- `slice_position::Real`: Position of the slice in cm along the axis perpendicular to it: z for `:axial`, y for `:coronal` and
  x for `:sagittal`. Only for slices.
- `intensities`: [`CTSheppLoganIntensities`](@ref), [`MRISheppLoganIntensities`](@ref), custom
  [`SheppLoganIntensities`](@ref), or a selection of ellipsoids created by [`SheppLoganMask`](@ref)
- `eltype`: Element type of the array, such as `Float64` or `ComplexF32`. Masks always have the element type `Bool`.
- `supersample::Integer`: Sample points per voxel along each dimension of the volume or slice. Each voxel holds the mean of the samples,
  spread evenly over the voxel, instead of a single sample at its center. Voxels at the edges then get partial-volume
  values, and the k-space of the phantom has less aliasing. A slice is averaged only in its plane. Rendering takes
  `supersample^2` (slice) or `supersample^3` (volume) times as long. Not available for masks and integer element types.

# Returns
An `Array{eltype}` of size `(nx, ny, nz)`, or `(nx, ny)` for a slice. With a mask, the result is a `BitArray`.

An `ArgumentError` is thrown for invalid arguments, and if `eltype` cannot hold the intensities, such as an integer type
with the default values.

# Example
```jldoctest
julia> using GeometricMedicalPhantoms

julia> slice = create_shepp_logan_phantom(128, 128, :axial; intensities = MRISheppLoganIntensities());

julia> size(slice), eltype(slice)
((128, 128), Float32)
```
"""
function create_shepp_logan_phantom(nx::Int, ny::Int, nz::Int; fov = (20.0, 20.0, 20.0), intensities::SheppLoganIntensities = CTSheppLoganIntensities(), eltype::Type{T} = Float32, supersample::Integer = 1) where {T}
    fov_cm = check_grid((nx, ny, nz), fov)
    check_intensities(intensities, supersample, T)

    # The closure reads the element type and the mask flag from types, so they stay constants.
    return render_supersampled(supersample, Val(3)) do offset
        ax_xn = voxel_axis(nx, fov_cm[1], offset[1]) ./ SHEPP_LOGAN_SCALE_CM
        ax_yn = voxel_axis(ny, fov_cm[2], offset[2]) ./ SHEPP_LOGAN_SCALE_CM
        ax_zn = voxel_axis(nz, fov_cm[3], offset[3]) ./ SHEPP_LOGAN_SCALE_CM

        phantom = if intensities isa SheppLoganIntensities{Bool}
            falses(nx, ny, nz)
        else
            zeros(T, nx, ny, nz)
        end

        ctx = DrawContext3D(phantom, ax_xn, ax_yn, ax_zn)
        draw_shepp_logan_shapes!(ctx, intensities)

        phantom
    end
end


function create_shepp_logan_phantom(nx::Int, ny::Int, axis::Symbol; fov = (20.0, 20.0), slice_position::Real = 0.0, intensities::SheppLoganIntensities = CTSheppLoganIntensities(), eltype::Type{T} = Float32, supersample::Integer = 1) where {T}
    fov_cm = check_grid((nx, ny), fov)
    check_slice_position(slice_position)
    # Use explicit if/elseif with literal Val symbols so JET can infer Val{:axial} etc.
    # The element type is passed positionally: as a keyword it would widen to `DataType`.
    kw = (; fov = fov_cm, slice_position, intensities, supersample)
    if axis === :axial
        return _create_shepp_logan_2d(nx, ny, Val(:axial), T; kw...)
    elseif axis === :coronal
        return _create_shepp_logan_2d(nx, ny, Val(:coronal), T; kw...)
    elseif axis === :sagittal
        return _create_shepp_logan_2d(nx, ny, Val(:sagittal), T; kw...)
    else
        throw(ArgumentError("axis must be :axial, :coronal, or :sagittal"))
    end
end

function _create_shepp_logan_2d(nx::Int, ny::Int, ::Val{A}, ::Type{T}; fov, slice_position, intensities::SheppLoganIntensities, supersample::Integer) where {A, T}
    check_intensities(intensities, supersample, T)

    ax_3_val = slice_position ./ SHEPP_LOGAN_SCALE_CM
    return render_supersampled(supersample, Val(2)) do offset
        ax_1n = voxel_axis(nx, fov[1], offset[1]) ./ SHEPP_LOGAN_SCALE_CM
        ax_2n = voxel_axis(ny, fov[2], offset[2]) ./ SHEPP_LOGAN_SCALE_CM

        phantom = if intensities isa SheppLoganIntensities{Bool}
            falses(nx, ny)
        else
            zeros(T, nx, ny)
        end

        # A is a compile-time constant here — DrawContext2D{A} is fully typed.
        ctx = DrawContext2D{A}(phantom, ax_1n, ax_2n, ax_3_val)
        draw_shepp_logan_shapes!(ctx, intensities)

        phantom
    end
end
