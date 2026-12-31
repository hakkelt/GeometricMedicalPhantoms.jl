"""
    count_voxels(phantom::AbstractArray, intensity::Real; atol=1f-6) -> Int
    count_voxels(phantom::AbstractArray, (low, high)) -> Int

Count the voxels with the given intensity, or with an intensity from `low` to `high`, including both. The difference to a
single intensity can be up to `atol`. For complex phantoms, only the real part is compared.

# Example
```jldoctest
julia> using GeometricMedicalPhantoms: count_voxels

julia> image = [0.25 0.08; 0.08 0.1];

julia> count_voxels(image, 0.08)
2

julia> count_voxels(image, (0.08, 0.11))
3
```
"""
function count_voxels(frame::AbstractArray, intensity::Real; atol = 1.0f-6)
    return count(x -> abs(real(x) - intensity) <= atol, frame)
end

function count_voxels(frame::AbstractArray, intensity_range::Tuple{Real, Real})
    min_int, max_int = intensity_range
    return count(x -> (real(x) >= min_int && real(x) <= max_int), frame)
end

"""
    calculate_volume(phantom::AbstractArray, intensity, fov; atol=1f-6)

Volume in liters of the voxels that [`count_voxels`](@ref GeometricMedicalPhantoms.count_voxels) finds.

# Arguments
- `phantom`: Volume of size `(nx, ny, nz)`, slice of size `(nx, ny)`, or volumes over time of size `(nx, ny, nz, nt)`. An
  array with three dimensions is always a volume. For slices over time, call the function for each slice.
- `intensity`: Intensity of the voxels, or a tuple with the lowest and highest intensity
- `fov`: Field of view in cm along x, y and z, a tuple or a vector. For a slice, the third element is the slice thickness.

# Keywords
- `atol::Real`: Largest difference to a single intensity

# Returns
A number for a volume or a slice, and a vector with one number per time frame for volumes over time.

# Example
```julia
using GeometricMedicalPhantoms
using GeometricMedicalPhantoms: calculate_volume

phantom = create_torso_phantom(128, 128, 128)
lung_volume = calculate_volume(phantom, 0.08, (30, 30, 30))

_, breathing = generate_respiratory_signal(4.0, 5.0)
frames = create_torso_phantom(64, 64, 64; respiratory_signal = breathing)
lung_volumes = calculate_volume(frames, 0.08, (30, 30, 30))

slices = create_torso_phantom(64, 64, :axial; respiratory_signal = breathing)
lung_volumes_in_slice = [calculate_volume(slice, 0.08, (30, 30, 0.5)) for slice in eachslice(slices; dims = 3)]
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
