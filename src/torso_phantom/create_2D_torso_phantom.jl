function create_torso_phantom(nx::Int, ny::Int, axis::Symbol; fov = (30, 30), slice_position::Real = 0.0, respiratory_signal = nothing, cardiac_volumes = nothing, intensities::TorsoIntensities = TorsoIntensities(), eltype::Type{T} = Float32, supersample::Integer = 1, max_threads::Integer = Threads.nthreads()) where {T}
    # 1) Validate inputs
    fov_cm = check_grid((nx, ny), fov)
    check_slice_position(slice_position)
    max_threads >= 1 || throw(ArgumentError("max_threads must be at least 1"))
    # Use explicit if/elseif with literal Val symbols so JET can infer Val{:axial} etc.
    # The element type is passed positionally: as a keyword it would widen to `DataType`.
    kw = (; fov = fov_cm, slice_position, respiratory_signal, cardiac_volumes, intensities, supersample, max_threads)
    if axis === :axial
        return _create_torso_phantom_2d(nx, ny, Val(:axial), T; kw...)
    elseif axis === :coronal
        return _create_torso_phantom_2d(nx, ny, Val(:coronal), T; kw...)
    elseif axis === :sagittal
        return _create_torso_phantom_2d(nx, ny, Val(:sagittal), T; kw...)
    else
        throw(ArgumentError("axis must be :axial, :coronal, or :sagittal"))
    end
end

function _create_torso_phantom_2d(nx::Int, ny::Int, ::Val{A}, eltype::Type{T}; fov, slice_position, respiratory_signal, cardiac_volumes, intensities::TorsoIntensities, supersample::Integer, max_threads::Integer) where {A, T}
    signal, volumes, nt = setup_and_validate_motion_signals(respiratory_signal, cardiac_volumes)
    scales = precompute_cardiac_scales(volumes, nt)
    check_supersample_eltype(supersample, has_mask(intensities), T)
    check_eltype(intensity_values(intensities), T)
    frames = render_supersampled(supersample, Val(2)) do offset
        _render_torso_phantom_2d(nx, ny, Val(A), T, offset; fov, slice_position, signal, scales, intensities, max_threads)
    end
    is_static = isnothing(respiratory_signal) && isnothing(cardiac_volumes)
    return to_bitarray_if_mask(is_static ? reshape(frames, nx, ny) : frames, intensities)
end

function _render_torso_phantom_2d(nx::Int, ny::Int, ::Val{A}, eltype::Type{T}, offset; fov, slice_position, signal, scales, intensities::TorsoIntensities, max_threads::Integer) where {A, T}
    # 2) Define axes
    ax_1n, ax_2n, ax_3_val = define_phantom_axes_2d(nx, ny, fov, slice_position, offset)
    nt = length(signal)

    # 3) Allocate output phantom array
    E = phantom_eltype(intensities, T)
    phantom3d, static_image = Array{E}(undef, nx, ny, nt), zeros(E, nx, ny)
    static_bone_mask = fill(false, nx, ny)

    # 4) Create drawing context — A is now a compile-time constant
    ctx = DrawContext2D{A}(static_image, ax_1n, ax_2n, ax_3_val)
    ctx_bone = DrawContext2D{A}(static_bone_mask, ax_1n, ax_2n, ax_3_val)

    # 5) Draw static structures once
    draw_torso_static_shapes!(ctx, intensities)
    draw_static_bones!(ctx_bone, MaskingIntensityValue(true))
    static_bones_indices = findall(static_bone_mask)

    # 6) Draw dynamic structures for each time frame
    if nt == 1
        motion_params = calculate_motion_parameters(signal[1], scales[1])
        draw_dynamic_shapes!(ctx, motion_params, intensities)
        static_image[static_bones_indices] .= intensities.bones  # Draw bones last to overlay
        phantom3d[:, :, 1] .= static_image
    else
        # No `threadlocal` here: its closure would capture `static_image`, which fails on ARM processors.
        nchunks = min(nt, Threads.nthreads(), max_threads)
        @batch for c in 1:nchunks
            frame = frame_buffer(static_image)
            for m in ((c - 1) * nt ÷ nchunks + 1):(c * nt ÷ nchunks)
                motion_params = calculate_motion_parameters(signal[m], scales[m])
                copyto!(frame, static_image)
                draw_dynamic_shapes!(DrawContext2D{A}(frame, ax_1n, ax_2n, ax_3_val), motion_params, intensities)
                frame[static_bones_indices] .= intensities.bones  # Draw bones last to overlay
                phantom3d[:, :, m] .= frame
            end
        end
    end
    return phantom3d
end

"""
Helper function to define 2D coordinate axes for phantom slice generation.
Returns (ax_1n, ax_2n, ax_3_val) based on slice orientation.
"""
function define_phantom_axes_2d(nx::Int, ny::Int, fov::Tuple, slice_position::Real, offset = (0.0, 0.0))
    # Create axes for the two in-plane dimensions
    ax_1 = voxel_axis(nx, fov[1], offset[1])
    ax_2 = voxel_axis(ny, fov[2], offset[2])

    # Normalize to [-1, 1] range
    ax_1n = @. 2 * ax_1 / TORSO_REFERENCE_FOV_CM
    ax_2n = @. 2 * ax_2 / TORSO_REFERENCE_FOV_CM
    ax_3_val = 2 * slice_position / TORSO_REFERENCE_FOV_CM  # Normalized slice position

    return (ax_1n, ax_2n, ax_3_val)
end
