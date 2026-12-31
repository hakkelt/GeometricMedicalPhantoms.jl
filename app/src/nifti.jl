# NIfTI.jl stores Bool arrays as single bits, which few programs can read.
nifti_data(data::Array{Bool}) = Array{UInt8}(data)
nifti_data(data::Array{Float32}) = data

# `voxel_size` is in mm.
function save_nifti(path::String, data::Array, voxel_size::NTuple{3, Float64})
    all(<=(typemax(Int16)), size(data)) || fail("NIfTI output is limited to 32767 voxels per dimension.")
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
