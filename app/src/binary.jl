# Helpers of the writers of binary files

const FileNumber = Union{Int16, Int32, UInt8, UInt16, UInt32, UInt64, Float32}
write_le(io::IO, xs::Vararg{FileNumber, N}) where {N} = foreach(x -> write(io, htol(x)), xs)

as_bytes(data::Array) = reinterpret(UInt8, vec(data))

const CRC32_POLYNOMIAL = 0xedb88320 # bit-reversed

function crc32_table()
    table = Vector{UInt32}(undef, 256) # one entry for each value of a byte
    for i in eachindex(table)
        c = UInt32(i - 1)
        for _ in 1:8
            c = isodd(c) ? xor(CRC32_POLYNOMIAL, c >> 1) : c >> 1
        end
        table[i] = c
    end
    return table
end

const CRC32_TABLE = crc32_table()

# CRC-32 of ZIP and PNG. Pass the result of the previous part to continue a checksum.
function crc32(bytes::AbstractVector{UInt8}, crc::UInt32 = 0x00000000)
    c = ~crc
    for b in bytes
        c = xor(CRC32_TABLE[Int(xor(c, b) & 0xff) + 1], c >> 8)
    end
    return ~c
end
