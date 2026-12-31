# NIfTI.jl stores Bool arrays as single bits, which few programs can read.
nifti_data(data::Array{Bool}) = Array{UInt8}(data)
nifti_data(data::Array{Float32}) = data

# `voxel_size` is in mm. NIfTI reserves the third dimension for space and the fourth one for time, so the
# frames of a slice need a third dimension of size 1.
function save_nifti(path::String, data::Array, voxel_size::NTuple{3, Float64}, is_slice::Bool)
    all(<=(typemax(Int16)), size(data)) || fail("NIfTI output is limited to 32767 voxels per dimension.")
    if is_slice && data isa Array{<:Any, 3}
        write_nifti(path, reshape(data, size(data, 1), size(data, 2), 1, size(data, 3)), voxel_size)
    else
        write_nifti(path, data, voxel_size)
    end
    return nothing
end

function write_nifti(path::String, data::Array, voxel_size::NTuple{3, Float64})
    volume = NIVolume(nifti_data(data); voxel_size)
    write_file(path) do io
        if endswith(lowercase(path), ".gz")
            compressed = GzipCompressorStream(io)
            write(compressed, volume)
            close(compressed)
        else
            write(io, volume)
        end
    end
    return nothing
end
