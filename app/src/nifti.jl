nifti_type(::Type{Float32}) = (Int16(16), Int16(32)) # data type code and bits per voxel
nifti_type(::Type{Bool}) = (Int16(2), Int16(8))

# Header of a NIfTI-1 file (.nii) with unit voxel size
function nifti_header(data::Array{T}) where {T}
    all(<=(typemax(Int16)), size(data)) || fail("NIfTI output is limited to 32767 voxels per dimension.")
    type, bits = nifti_type(T)
    io = IOBuffer()
    write_le(io, Int32(348))
    write(io, zeros(UInt8, 36))
    write_le(io, Int16(ndims(data)))
    for d in 1:7
        write_le(io, Int16(size(data, d)))
    end
    write(io, zeros(UInt8, 14))
    write_le(io, type, bits, Int16(0))
    write_le(io, 1.0f0, 1.0f0, 1.0f0, 1.0f0, 1.0f0, 0.0f0, 0.0f0, 0.0f0) # voxel size
    write_le(io, 352.0f0, 1.0f0, 0.0f0) # data offset, scaling
    write(io, zeros(UInt8, 3))
    write_le(io, 0x12) # units: mm and ms
    write(io, zeros(UInt8, 220))
    write_all(io, "n+1", zeros(UInt8, 5)) # the last 4 bytes state that there is no header extension
    return take!(io)
end

function save_nifti(path::String, data::Array)
    write_file(path) do io
        if endswith(lowercase(path), ".gz")
            compressed = GzipCompressorStream(io)
            write(compressed, nifti_header(data))
            write(compressed, as_bytes(data))
            close(compressed)
        else
            write(io, nifti_header(data))
            write(io, data)
        end
    end
    return nothing
end
