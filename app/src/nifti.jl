# NIfTI.jl stores Bool arrays as single bits, which few programs can read.
nifti_data(data::Array{Bool}) = Array{UInt8}(data)
nifti_data(data::Array{Float32}) = data

function save_nifti(path::String, data::Array)
    all(<=(typemax(Int16)), size(data)) || fail("NIfTI output is limited to 32767 voxels per dimension.")
    volume = NIVolume(nifti_data(data))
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
