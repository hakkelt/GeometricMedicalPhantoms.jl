# Checks the size and the field of view of a phantom, and returns the field of view as a tuple.
function check_grid(ns::NTuple{N, Int}, fov) where {N}
    all(>(0), ns) || throw(ArgumentError("the numbers of voxels nx, ny, nz must be positive integers"))
    length(fov) == N && all(f -> isfinite(f) && f > 0, fov) ||
        throw(ArgumentError(N == 2 ? "fov must have 2 positive elements for a slice" : "fov must have 3 positive elements for a volume"))
    return ntuple(d -> Float64(fov[d]), Val(N))
end

check_slice_position(slice_position::Real) =
    isfinite(slice_position) || throw(ArgumentError("slice_position must be finite"))

check_positive(value::Real, name::String) =
    0 < value < Inf || throw(ArgumentError("$name must be positive and finite"))

# Time points of a signal: 0, 1/fs, 2/fs, ... up to duration - 1/fs
function signal_times(duration::Real, fs::Real)
    check_positive(duration, "duration")
    check_positive(fs, "fs")
    t = 0:(1 / fs):(duration - 1 / fs)
    isempty(t) && throw(ArgumentError("duration must cover at least one sample, so it must not be shorter than 1 / fs"))
    return t
end

# The drawing loops skip bounds checks, so the axes must have exactly one coordinate for every voxel.
function check_axes(image::AbstractArray{<:Any, N}, axs::Vararg{AbstractVector, N}) where {N}
    Base.require_one_based_indexing(image, axs...)
    size(image) == map(length, axs) || throw(ArgumentError("the lengths of the axes must match the size of the array"))
    return nothing
end
