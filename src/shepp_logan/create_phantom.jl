# Length in cm of one unit of the normalized coordinates in which the shapes are defined
const SHEPP_LOGAN_SCALE_CM = 8

"""
    create_shepp_logan_phantom(nx, ny, nz; fov=(20,20,20), intensities=CTSheppLoganIntensities(), eltype=Float32, supersample=1)
    create_shepp_logan_phantom(nx, ny, axis; fov=(20,20), slice_position=0.0, intensities=CTSheppLoganIntensities(), eltype=Float32, supersample=1)

Generate a 3D Shepp-Logan phantom or a 2D slice of it.

For a 2D slice, provide `nx`, `ny`, and an `axis` (`:axial`, `:coronal`, `:sagittal`). The `slice_position` determines where the slice is taken.
The keyword `intensities` accepts `CTSheppLoganIntensities()` (default) or `MRISheppLoganIntensities()`.

# Parameters
- `nx`, `ny`, `nz`: Number of voxels in x, y, and z dimensions for 3D phantom; for 2D slice, `nx` and `ny` are used.
- `fov`: Field of view in cm in each dimension, a tuple or a vector (default is (20, 20, 20) for 3D and (20, 20) for 2D).
- `intensities`: Shepp-Logan intensities, defaulting to `CTSheppLoganIntensities()`, but accepts `MRISheppLoganIntensities()` or any custom `SheppLoganIntensities` struct.
- `eltype`: Data type for the phantom array (default is `Float32`).
- `supersample`: Number of sample points per voxel along each in-plane (2D) or spatial (3D)
  dimension (default is `1`). Each voxel holds the mean of `supersample^D` point samples, spread
  evenly over the voxel, instead of the single sample at its centre. This approximates the
  average of the object over the voxel (area sampling), so edges get partial-volume values and
  the phantom's spectrum aliases far less, which matters when the phantom serves as ground truth
  for simulated k-space. A 2D slice is averaged in-plane only. Rendering takes `supersample^D`
  times as long; memory is that of two phantoms. Not available for mask phantoms.
"""
function create_shepp_logan_phantom(nx::Int, ny::Int, nz::Int; fov = (20.0, 20.0, 20.0), intensities::SheppLoganIntensities = CTSheppLoganIntensities(), eltype::Type{T} = Float32, supersample::Integer = 1) where {T}
    fov_cm = check_grid((nx, ny, nz), fov)
    check_supersample_eltype(supersample, has_mask(intensities), T)
    check_eltype(intensity_values(intensities), T)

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
    check_supersample_eltype(supersample, has_mask(intensities), T)
    check_eltype(intensity_values(intensities), T)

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
