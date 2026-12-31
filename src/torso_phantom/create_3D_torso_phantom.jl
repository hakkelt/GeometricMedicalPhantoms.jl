# Fits the whole phantom
const DEFAULT_TORSO_FOV_CM = (30, 30, 30)

"""
    create_torso_phantom(nx, ny, nz; fov=(30, 30, 30), respiratory_signal=nothing, cardiac_volumes=nothing, intensities=TorsoIntensities(), eltype=Float32, supersample=1, max_threads=Threads.nthreads())
    create_torso_phantom(nx, ny, axis; fov=(30, 30), slice_position=0.0, respiratory_signal=nothing, cardiac_volumes=nothing, intensities=TorsoIntensities(), eltype=Float32, supersample=1, max_threads=Threads.nthreads())

Generate a 3D torso phantom, or a 2D slice of it, optionally with breathing and heartbeat.

The x axis points to the left side of the body, the y axis to the back, and the z axis to the head. The size of the body
does not depend on the field of view. The arms reach 19 cm from the center, so the default field of view cuts them off.

# Arguments
- `nx`, `ny`, `nz`: Numbers of voxels along x, y and z. For a slice, `nx` and `ny` are the sizes of the image.
- `axis::Symbol`: Orientation of the slice. The dimensions of the image are (x, y) for `:axial`, (x, z) for `:coronal` and
  (y, z) for `:sagittal`.

# Keywords
- `fov`: Field of view in cm along each dimension of the volume or slice, a tuple or a vector
- `slice_position::Real`: Position of the slice in cm along the axis perpendicular to it: z for `:axial`, y for `:coronal` and
  x for `:sagittal`. Only for slices.
- `respiratory_signal`: Vector of lung volumes in liters, one per time frame, between 1.2 and 6 L, see
  [`generate_respiratory_signal`](@ref). If only `cardiac_volumes` is given, the lung volume is 2.7 L.
- `cardiac_volumes`: Named tuple of vectors `lv`, `rv`, `la` and `ra` with the volumes of the heart chambers in mL, one per
  time frame, between 30 and 250 mL for the ventricles and between 10 and 100 mL for the atria, see
  [`generate_cardiac_signals`](@ref). If only `respiratory_signal` is given, the volumes are 77.4, 88.5, 39.3 and 39.4 mL.
- `intensities`: [`TorsoIntensities`](@ref), or a selection of tissues created by [`TorsoMask`](@ref)
- `eltype`: Element type of the array, such as `Float64` or `ComplexF32`. Masks always have the element type `Bool`.
- `supersample::Integer`: Sample points per voxel along each dimension of the volume or slice. Each voxel holds the mean of the samples,
  spread evenly over the voxel, instead of a single sample at its center. Voxels at the edges then get partial-volume
  values, and the k-space of the phantom has less aliasing. A slice is averaged only in its plane. Rendering takes
  `supersample^2` (slice) or `supersample^3` (volume) times as long. Not available for masks and integer element types.
- `max_threads::Integer`: Largest number of threads that render the time frames. A static phantom is rendered by one
  thread.

# Returns
An `Array{eltype}` of size `(nx, ny, nz)`, or `(nx, ny)` for a slice. With a respiratory or cardiac signal, the time is an
additional last dimension, also if the signal has a single sample. With a mask, the result is a `BitArray`.

An `ArgumentError` is thrown for invalid arguments, if the signals have different lengths or values outside the ranges
above, and if `eltype` cannot hold the intensities, such as an integer type with the default values.

# Description
The phantom consists of the following simplified structures:
- Body: outer boundary of the neck, shoulders, arms, chest and abdomen
- Lungs: upper and lower lobes, and the domes of the diaphragm
- Heart: walls and blood of the ventricles and atria
- Vessels: aorta, pulmonary artery with its branches, and superior vena cava
- Bones: spine with 14 vertebrae, 9 pairs of ribs, and arm bones
- Liver and stomach

# Example
```jldoctest
julia> using GeometricMedicalPhantoms

julia> size(create_torso_phantom(64, 64, 64))
(64, 64, 64)

julia> _, breathing = generate_respiratory_signal(4.0, 5.0);

julia> size(create_torso_phantom(64, 64, :coronal; respiratory_signal = breathing))
(64, 64, 20)

julia> typeof(create_torso_phantom(64, 64, 64; intensities = TorsoMask(lung = true)))
BitArray{3}
```
"""
function create_torso_phantom(nx::Int, ny::Int, nz::Int; fov = DEFAULT_TORSO_FOV_CM, respiratory_signal = nothing, cardiac_volumes = nothing, intensities::TorsoIntensities = TorsoIntensities(), eltype::Type{T} = Float32, supersample::Integer = 1, max_threads::Integer = Threads.nthreads()) where {T}
    # 1) Validate inputs
    fov_cm = check_grid((nx, ny, nz), fov)
    max_threads >= 1 || throw(ArgumentError("max_threads must be at least 1"))
    signal, scales = torso_motion(respiratory_signal, cardiac_volumes)
    check_intensities(intensities, supersample, T)

    # 2) Allocate output phantom array
    phantom4d = render_supersampled(supersample, Val(3)) do offset
        frames = Array{phantom_eltype(intensities, T)}(undef, nx, ny, nz, length(signal))
        draw_3D_torso_phantom!(frames, fov_cm, intensities, signal, scales, offset; max_threads)
        frames
    end
    is_static = isnothing(respiratory_signal) && isnothing(cardiac_volumes)
    return to_bitarray_if_mask(is_static ? reshape(phantom4d, nx, ny, nz) : phantom4d, intensities)
end

# `signal` and `scales` hold the lung volume and the scales of the heart in every frame.
function draw_3D_torso_phantom!(phantom4d, fov, intensities, signal, scales, offset = (0.0, 0.0, 0.0); max_threads = Threads.nthreads())
    # 3) Define axes
    nx, ny, nz, nt = size(phantom4d)
    static_image, static_bones_mask = zeros(eltype(phantom4d), nx, ny, nz), fill(false, nx, ny, nz)
    ax_xn, ax_yn, ax_zn = define_phantom_axes(nx, ny, nz, fov, offset)

    # 4) Draw static structures once
    ctx = DrawContext3D(static_image, ax_xn, ax_yn, ax_zn)
    ctx_bone = DrawContext3D(static_bones_mask, ax_xn, ax_yn, ax_zn)
    draw_torso_static_shapes!(ctx, intensities)
    draw_static_bones!(ctx_bone, MaskingIntensityValue(true))
    static_bones_indices = findall(static_bones_mask)

    # 5) Draw dynamic structures for each time frame
    if nt == 1
        motion_params = calculate_motion_parameters(signal[1], scales[1])
        draw_dynamic_shapes!(DrawContext3D(static_image, ax_xn, ax_yn, ax_zn), motion_params, intensities)
        static_image[static_bones_indices] .= intensities.bones  # Draw bones last to overlay
        phantom4d[:, :, :, 1] .= static_image
    else
        # No `threadlocal` here: its closure would capture `static_image`, which fails on ARM processors.
        nchunks = min(nt, Threads.nthreads(), max_threads)
        @batch for c in 1:nchunks
            frame = frame_buffer(static_image)
            for m in ((c - 1) * nt ÷ nchunks + 1):(c * nt ÷ nchunks)
                motion_params = calculate_motion_parameters(signal[m], scales[m])
                copyto!(frame, static_image)
                draw_dynamic_shapes!(DrawContext3D(frame, ax_xn, ax_yn, ax_zn), motion_params, intensities)
                frame[static_bones_indices] .= intensities.bones  # Draw bones last to overlay
                phantom4d[:, :, :, m] .= frame
            end
        end
    end
    return
end

# Polyester passes arrays as pointer-backed wrappers, for which `similar` does not return an `Array`.
frame_buffer(image::AbstractArray{T, N}) where {T, N} = Array{T, N}(undef, size(image))

"""
Helper function to define coordinate axes for phantom generation.
Returns normalized axes in the range [-1, 1].
"""
function define_phantom_axes(nx::Int, ny::Int, nz::Int, fov::Tuple, offset = (0.0, 0.0, 0.0))
    ax_x = voxel_axis(nx, fov[1], offset[1])
    ax_y = voxel_axis(ny, fov[2], offset[2])
    ax_z = voxel_axis(nz, fov[3], offset[3])

    # Normalize to [-1, 1] range for easier ellipsoid definitions
    ax_xn = @. 2 * ax_x / TORSO_REFERENCE_FOV_CM
    ax_yn = @. 2 * ax_y / TORSO_REFERENCE_FOV_CM
    ax_zn = @. 2 * ax_z / TORSO_REFERENCE_FOV_CM

    return (ax_xn, ax_yn, ax_zn)
end
