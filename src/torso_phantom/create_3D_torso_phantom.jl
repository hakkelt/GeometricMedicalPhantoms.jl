# Fits the whole phantom
const DEFAULT_TORSO_FOV_CM = (30, 30, 30)

"""
    create_torso_phantom(nx::Int, ny::Int, nz::Int; fov=(30, 30, 30), respiratory_signal=nothing, cardiac_volumes=nothing, ti::TissueIntensities=TissueIntensities(), eltype=Float32, supersample=1, max_threads=Threads.nthreads())
    create_torso_phantom(nx::Int, ny::Int, axis::Symbol; fov=(30, 30), slice_position=0.0, respiratory_signal=nothing, cardiac_volumes=nothing, ti::TissueIntensities=TissueIntensities(), eltype=Float32, supersample=1, max_threads=Threads.nthreads())

Generate a 3D torso phantom, or a 2D slice of it, with anatomical structures including torso outline, lungs, heart, and vessels.

# Arguments
- `nx::Int=128`: Number of voxels in x-direction
- `ny::Int=128`: Number of voxels in y-direction  
- `nz::Int=128`: Number of voxels in z-direction (ignored for 2D slice generation)
- `axis::Symbol`: Slice orientation for 2D phantom - `:axial`, `:coronal`, or `:sagittal` (ignored for 3D phantom)

# Keywords
- `fov::Tuple=(30, 30, 30)`: Field of view in cm for (x, y, z) directions for 3D phantom; for 2D phantom, only first two elements are used
- `slice_position::Real=0.0`: Position of the slice in cm (in the third dimension) for 2D phantom generation; ignored for 3D phantom
- `respiratory_signal::Union{Nothing,AbstractVector}=nothing`: Respiratory signal in liters, one value per time frame
- `cardiac_volumes::Union{Nothing,NamedTuple}=nothing`: Cardiac volumes in mL, one value per time frame; must have fields :lv, :rv, :la, :ra
- `ti::TissueIntensities=TissueIntensities()`: Intensities of the tissues, or a selection of tissues created by [`TissueMask`](@ref)
- `eltype=Float32`: Element type for the generated phantom array (Float32, Float64, ComplexF32, ComplexF64, etc.). When TissueMask is passed, returns BitArray regardless of eltype.
- `supersample=1`: Sample points per voxel along each spatial (3D) or in-plane (2D) dimension. Each voxel holds the mean of `supersample^D` point samples spread evenly over the voxel (area sampling), which reduces the aliasing of the rasterized phantom in k-space. Rendering takes `supersample^D` times as long. Not available with `TissueMask`.
- `max_threads=Threads.nthreads()`: Largest number of threads that render the time frames. A static phantom is rendered by one thread.

# Returns
An `Array{eltype}` of size `(nx, ny, nz)`, or `(nx, ny)` for a slice. With a respiratory or cardiac signal, the time is an additional last dimension, also if the signal has a single sample. The result is a `BitArray` if `ti` is a mask.

# Description
Creates a simplified anatomical torso phantom with the following structures:
- Torso: Multi-segment outer boundary (upper/middle/lower) for realistic shape
- Lungs: Multiple ellipsoids representing left/right lung lobes
- Heart: Multiple ellipsoids for ventricles and atria
- Vessels: Aorta, pulmonary artery, and superior vena cava
- Spine: Vertebral column with 12 vertebrae
- Ribs: Paired rib structures arranged in 9 levels
- Liver and Stomach: Basic ellipsoidal shapes in the abdomen

# Example
```julia
phantom = create_torso_phantom(128, 128, 128)  # Float32
phantom_f64 = create_torso_phantom(128, 128, 128; eltype=Float64)
phantom_complex = create_torso_phantom(128, 128, 128; eltype=ComplexF32)

# Create binary mask for lung tissue
lung_mask = TissueMask(lung=true)
phantom_mask = create_torso_phantom(128, 128, 128; ti=lung_mask)  # BitArray
```
"""
function create_torso_phantom(nx::Int = 128, ny::Int = 128, nz::Int = 128; fov = DEFAULT_TORSO_FOV_CM, respiratory_signal = nothing, cardiac_volumes = nothing, ti::TissueIntensities = TissueIntensities(), eltype::Type{T} = Float32, supersample::Integer = 1, max_threads::Integer = Threads.nthreads()) where {T}
    # 1) Validate inputs
    if nx <= 0 || ny <= 0 || nz <= 0
        throw(ArgumentError("nx, ny, nz must be positive integers"))
    end
    max_threads >= 1 || throw(ArgumentError("max_threads must be at least 1"))
    length(fov) == 3 || throw(ArgumentError("fov must have 3 elements for 3D phantom"))

    # 2) Allocate output phantom array
    resp_length = isnothing(respiratory_signal) ? 1 : length(respiratory_signal)
    cardiac_length = isnothing(cardiac_volumes) ? 1 : length(cardiac_volumes.lv)
    nt = max(resp_length, cardiac_length)
    check_supersample_eltype(supersample, ti isa TissueIntensities{Bool}, T)
    phantom4d = render_supersampled(supersample, Val(3)) do offset
        frames, static_image = preallocate_phantom_array(nx, ny, nz, nt, T, ti)
        static_bones_mask = fill(false, nx, ny, nz)
        draw_3D_torso_phantom!(frames, static_image, static_bones_mask, fov, ti, respiratory_signal, cardiac_volumes, offset; max_threads)
        frames
    end
    is_static = isnothing(respiratory_signal) && isnothing(cardiac_volumes)
    return to_bitarray_if_mask(is_static ? reshape(phantom4d, nx, ny, nz) : phantom4d, ti)
end

function preallocate_phantom_array(nx, ny, nz, nt, ::Type{T}, ::TissueIntensities{Bool}) where {T}
    return Array{Bool, 4}(undef, nx, ny, nz, nt), fill(false, nx, ny, nz)
end

function preallocate_phantom_array(nx, ny, nz, nt, ::Type{T}, ::TissueIntensities) where {T}
    return Array{T, 4}(undef, nx, ny, nz, nt), zeros(T, nx, ny, nz)
end

function to_bitarray_if_mask(phantom, ::TissueIntensities{Bool})
    return BitArray(phantom)
end

function to_bitarray_if_mask(phantom, ::TissueIntensities)
    return phantom
end

function draw_3D_torso_phantom!(phantom4d, static_image, static_bones_mask, fov, ti, respiratory_signal, cardiac_volumes, offset = (0.0, 0.0, 0.0); max_threads = Threads.nthreads())
    # 3) Setup motion signals and parameters
    nx, ny, nz, nt = size(phantom4d)
    ax_xn, ax_yn, ax_zn = define_phantom_axes(nx, ny, nz, fov, offset)
    respiratory_signal, cardiac_volumes, nt = setup_and_validate_motion_signals(respiratory_signal, cardiac_volumes)
    scales = precompute_cardiac_scales(cardiac_volumes, nt)

    # 4) Draw static structures once
    ctx = DrawContext3D(static_image, ax_xn, ax_yn, ax_zn)
    ctx_bone = DrawContext3D(static_bones_mask, ax_xn, ax_yn, ax_zn)
    draw_torso_static_shapes!(ctx, ti)
    draw_static_bones!(ctx_bone, MaskingIntensityValue(true))
    static_bones_indices = findall(static_bones_mask)

    # 5) Draw dynamic structures for each time frame
    if nt == 1
        motion_params = calculate_motion_parameters(respiratory_signal[1], scales[1])
        draw_dynamic_shapes!(DrawContext3D(static_image, ax_xn, ax_yn, ax_zn), motion_params, ti)
        static_image[static_bones_indices] .= ti.bones  # Draw bones last to overlay
        phantom4d[:, :, :, 1] .= static_image
    else
        # No `threadlocal` here: its closure would capture `static_image`, which fails on ARM processors.
        nchunks = min(nt, Threads.nthreads(), max_threads)
        @batch for c in 1:nchunks
            frame = frame_buffer(static_image)
            for m in ((c - 1) * nt ÷ nchunks + 1):(c * nt ÷ nchunks)
                motion_params = calculate_motion_parameters(respiratory_signal[m], scales[m])
                copyto!(frame, static_image)
                draw_dynamic_shapes!(DrawContext3D(frame, ax_xn, ax_yn, ax_zn), motion_params, ti)
                frame[static_bones_indices] .= ti.bones  # Draw bones last to overlay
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
