# Checks the size and the field of view of a phantom, and returns the field of view as a tuple.
function check_grid(ns::NTuple{N, Int}, fov) where {N}
    all(>(0), ns) || throw(ArgumentError("the numbers of voxels nx, ny, nz must be positive integers"))
    length(fov) == N && all(f -> isfinite(f) && f > 0, fov) ||
        throw(ArgumentError(N == 2 ? "fov must have 2 positive elements for a slice" : "fov must have 3 positive elements for a volume"))
    return NTuple{N, Float64}(fov)
end

check_slice_position(slice_position::Real) =
    isfinite(slice_position) || throw(ArgumentError("slice_position must be finite"))

check_positive(value::Real, name::String) =
    0 < value < Inf || throw(ArgumentError("$name must be positive and finite"))

# Time points of a signal: 0, 1/fs, 2/fs, ... up to duration - 1/fs
function signal_times(duration::Real, fs::Real)
    check_positive(duration, "duration")
    check_positive(fs, "fs")
    # The product can be slightly smaller than the exact number of samples because of rounding.
    precision = max(eps(float(typeof(duration))), eps(float(typeof(fs))))
    n = floor(Int, duration * fs * (1 + 4 * precision))
    n >= 1 || throw(ArgumentError("duration must cover at least one sample, so it must not be shorter than 1 / fs"))
    return (0:(n - 1)) ./ fs
end

# The integral over time of a rate that varies around 1: 1 + amplitude * sin(2π * frequency * t)
modulated_time(t, amplitude::Float64, frequency::Float64) = @. t + amplitude * π * frequency * (t * sinc(frequency * t))^2

# Mean distance between the coordinates of an axis with at least two points
axis_spacing(ax::AbstractVector) = (last(ax) - first(ax)) / (length(ax) - 1)

evenly_increasing(ax::AbstractRange) = length(ax) <= 1 || step(ax) > 0
function evenly_increasing(ax::AbstractVector)
    length(ax) <= 1 && return true
    spacing = axis_spacing(ax)
    return spacing > 0 && all(i -> abs(ax[i] - first(ax) - (i - firstindex(ax)) * spacing) <= 0.01 * spacing, eachindex(ax))
end

# The drawing loops skip bounds checks, so the axes must have exactly one coordinate for every voxel.
# `idx_range` assumes that the coordinates increase in even steps.
function check_axes(image::AbstractArray{<:Any, N}, axs::Vararg{AbstractVector, N}) where {N}
    size(image) == map(length, axs) || throw(ArgumentError("the lengths of the axes must match the size of the array"))
    axes(image) == map(eachindex, axs) || throw(ArgumentError("the indices of the axes must match the indices of the array"))
    # With axes of different types, `all(evenly_increasing, axs)` cannot be compiled with `juliac --trim=safe`.
    all(map(evenly_increasing, axs)) ||
        throw(ArgumentError("the axes must be evenly spaced and increasing; reverse the image after drawing to flip an axis"))
    return nothing
end

# Checks that the array elements can hold the intensities
function check_eltype(values, ::Type{T}) where {T}
    T <: Real && !all(isreal, values) &&
        throw(ArgumentError("the intensities are complex, so the phantom needs a complex element type, such as eltype = ComplexF32"))
    T <: Integer && !all(isinteger, values) &&
        throw(ArgumentError("the intensities are not integers, so the phantom needs a floating-point element type, such as eltype = Float32"))
    return nothing
end
