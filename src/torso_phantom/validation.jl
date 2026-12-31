"""
    count_voxels(frame::AbstractArray, intensity::Real; atol=1f-6) -> Int

Count the number of voxels in a frame with a specific intensity value.

# Arguments
- `frame::AbstractArray`: The phantom frame to analyze
- `intensity::Real`: The target intensity value to count
- `atol::Real=1f-6`: Tolerance for intensity matching

# Returns
- `Int`: Number of voxels matching the intensity

# Example
```julia
frame = phantom[:, :, :, 1]
lung_count = count_voxels(frame, 0.08f0)
```
"""
function count_voxels(frame::AbstractArray, intensity::Real; atol = 1.0f-6)
    return count(x -> abs(real(x) - intensity) <= atol, frame)
end

"""
    count_voxels(frame::AbstractArray, intensity_range::Tuple{Real, Real}) -> Int

Count the number of voxels in a frame within a specific intensity range.

# Arguments
- `frame::AbstractArray`: The phantom frame to analyze
- `intensity_range::Tuple{Real, Real}`: Min and max intensity values (inclusive)

# Returns
- `Int`: Number of voxels within the intensity range

# Example
```julia
frame = phantom[:, :, :, 1]
lung_count = count_voxels(frame, (0.075f0, 0.11f0))
```
"""
function count_voxels(frame::AbstractArray, intensity_range::Tuple{Real, Real})
    min_int, max_int = intensity_range
    return count(x -> (real(x) >= min_int && real(x) <= max_int), frame)
end

"""
    calculate_volume(phantom::AbstractArray, intensity, fov; atol=1f-6)

Calculate the volume in liters of voxels with a specific intensity or intensity range. The result is a number for a
volume or a slice, and a vector with one volume per time frame for a 4D array.

# Arguments
- `phantom::AbstractArray`: Phantom of size `(nx, ny, nz)`, slice of size `(nx, ny)`, or volumes over time of size `(nx, ny, nz, nt)`
- `intensity`: Either a single intensity value or a tuple (min, max) for range
- `fov`: Field of view in cm along x, y and z, a tuple or a vector; for a 2D slice, the third element is the slice thickness

# Keywords
- `atol::Real=1f-6`: Tolerance for intensity matching (only for single intensity)

# Example
```julia
phantom = create_torso_phantom(128, 128, 128)
lung_volume = calculate_volume(phantom, (0.075f0, 0.11f0), (30, 30, 30))

_, signal = generate_respiratory_signal(4.0, 5.0)
frames = create_torso_phantom(64, 64, 64; respiratory_signal = signal)
lung_volumes = calculate_volume(frames, (0.075f0, 0.11f0), (30, 30, 30))
```
"""
calculate_volume(frames::AbstractArray{<:Any, 4}, intensity, fov; atol = 1.0f-6) =
    [calculate_volume(frame, intensity, fov; atol) for frame in eachslice(frames; dims = 4)]

function calculate_volume(frame::AbstractArray, intensity, fov; atol = 1.0f-6)
    ndims(frame) <= 3 || throw(ArgumentError("the phantom must have at most 4 dimensions"))
    nx, ny, nz = size(frame, 1), size(frame, 2), size(frame, 3)
    fov_cm = check_grid((nx, ny, nz), fov)
    voxel_vol_cm3 = (fov_cm[1] / nx) * (fov_cm[2] / ny) * (fov_cm[3] / nz)
    voxel_vol_L = voxel_vol_cm3 / 1000.0

    voxel_count = if intensity isa Tuple
        count_voxels(frame, intensity)
    else
        count_voxels(frame, intensity; atol)
    end

    return voxel_count * voxel_vol_L
end
