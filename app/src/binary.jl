# Helpers of the writers of binary files

const FileNumber = Union{Int16, Int32, UInt8, UInt16, UInt32, UInt64, Float32}
write_le(io::IO, xs::Vararg{FileNumber, N}) where {N} = foreach(x -> write(io, htol(x)), xs)

as_bytes(data::Array) = reinterpret(UInt8, vec(data))

# CRC-32 of ZIP and PNG. Pass the result of the previous part to continue a checksum.
function crc32(bytes::AbstractVector{UInt8}, crc::UInt32 = 0x00000000)
    return (@ccall libz.crc32_z(crc::Culong, bytes::Ptr{UInt8}, length(bytes)::Csize_t)::Culong) % UInt32
end
