# NumPy arrays are written as an uncompressed ZIP archive (NPZ) with one NPY member per array.

function crc32_table()
    table = Vector{UInt32}(undef, 256)
    for i in eachindex(table)
        c = UInt32(i - 1)
        for _ in 1:8
            c = isodd(c) ? xor(0xedb88320, c >> 1) : c >> 1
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

const FileNumber = Union{Int16, Int32, UInt8, UInt16, UInt32, UInt64, Float32}
write_le(io::IO, xs::Vararg{FileNumber, N}) where {N} = foreach(x -> write(io, htol(x)), xs)

npy_type(::Type{Bool}) = "|b1"
npy_type(::Type{Float32}) = "<f4"
npy_type(::Type{Float64}) = "<f8"

function npy_header(data::Array{T}) where {T}
    shape = string("(", join(size(data), ", "), ndims(data) == 1 ? ",)" : ")")
    dict = string("{'descr': '", npy_type(T), "', 'fortran_order': True, 'shape': ", shape, ", }")
    # The data starts at a multiple of 64 bytes, and the header ends with a line feed.
    padded = string(pad_right(dict, 64 * cld(10 + ncodeunits(dict) + 1, 64) - 11), "\n")
    io = IOBuffer()
    write_all(io, 0x93, "NUMPY", 0x01, 0x00)
    write_le(io, UInt16(ncodeunits(padded)))
    write(io, padded)
    return take!(io)
end

as_bytes(data::Array) = reinterpret(UInt8, vec(data))

function save_npz(path::String, names::Vector{String}, arrays::Vector{<:Array})
    write_file(path) do io
        directory = IOBuffer()
        for (name, data) in zip(names, arrays)
            member = string(name, ".npy")
            header = npy_header(data)
            bytes = length(header) + sizeof(data)
            offset = position(io)
            offset + bytes < typemax(UInt32) - 1024 ||
                fail("NPY output is limited to 4 GB. Use the mat, cfl or nifti format instead.")
            crc = crc32(as_bytes(data), crc32(header))
            write_le(io, 0x04034b50, UInt16(20))
            for target in (io, directory)
                if target === directory
                    write_le(target, 0x02014b50, UInt16(20), UInt16(20))
                end
                # No flags, no compression, 1980-01-01 00:00
                write_le(target, 0x0000, 0x0000, 0x0000, 0x0021, crc, UInt32(bytes), UInt32(bytes))
                write_le(target, UInt16(ncodeunits(member)), 0x0000)
            end
            write_all(io, member, header)
            write(io, data)
            write_le(directory, 0x0000, 0x0000, 0x0000, 0x00000000, UInt32(offset))
            write(directory, member)
        end
        n = UInt16(length(names))
        entries = take!(directory)
        start = UInt32(position(io))
        write(io, entries)
        write_le(io, 0x06054b50, 0x0000, 0x0000, n, n, UInt32(length(entries)), start, 0x0000)
    end
    return nothing
end

read_le(data::Vector{UInt8}, ::Type{T}, position::Int) where {T} =
    ltoh(reinterpret(T, data[position:(position + sizeof(T) - 1)])[1])

# Reads a one-dimensional signal from an NPY file, or from the member "signal" (or else the last
# member) of an NPZ archive.
function read_npy_signal(path::String)
    data = read(path)
    length(data) > 30 || fail("Not a NumPy file: $path")
    read_le(data, UInt32, 1) == 0x04034b50 || return parse_npy(data, path)

    member = UInt8[]
    position = 1
    while position + 30 <= length(data) && read_le(data, UInt32, position) == 0x04034b50
        flags = read_le(data, UInt16, position + 6)
        method = read_le(data, UInt16, position + 8)
        # The sizes follow the data if bit 3 is set.
        method in (0x0000, 0x0008) && flags & 0x0008 == 0 || fail("Unsupported kind of NPZ archive: $path")
        bytes = Int(read_le(data, UInt32, position + 18))
        name_length = Int(read_le(data, UInt16, position + 26))
        extra_length = Int(read_le(data, UInt16, position + 28))
        name = String(data[(position + 30):(position + 29 + name_length)])
        # numpy.savez stores the uncompressed and the compressed size in the extra field (ZIP64).
        if bytes == 0xffffffff
            bytes = Int(read_le(data, UInt64, position + 30 + name_length + 12))
        end
        start = position + 30 + name_length + extra_length
        position = start + bytes
        position <= length(data) || fail("Incomplete NPZ archive: $path")
        member = data[start:(position - 1)]
        if method == 0x0008
            member = transcode(DeflateDecompressor, member)
        end
        name == "signal.npy" && break
    end
    return parse_npy(member, path)
end

function parse_npy(data::Vector{UInt8}, path::String)
    if length(data) < 12 || data[1:6] != UInt8[0x93, 0x4e, 0x55, 0x4d, 0x50, 0x59]
        fail("Not a NumPy file: $path")
    end
    version1 = data[7] == 0x01
    header_length = version1 ? Int(read_le(data, UInt16, 9)) : Int(read_le(data, UInt32, 9))
    header_start = version1 ? 11 : 13
    header = String(data[header_start:(header_start + header_length - 1)])
    shape = match(r"'shape': *\(([^)]*)\)", header)
    shape === nothing && fail("Invalid NumPy header: $path")
    n = 1
    longest = 1
    for token in eachsplit(something(shape.captures[1]), ',')
        isempty(strip(token)) && continue
        d = parse(Int, strip(token))
        n *= d
        longest = max(longest, d)
    end
    n == longest || fail("The signal in $path must be one-dimensional")
    values = data[(header_start + header_length):end]
    big_endian = occursin("'>", header)
    occursin("f8'", header) && return npy_values(values, Float64, n, big_endian)
    occursin("f4'", header) && return npy_values(values, Float32, n, big_endian)
    occursin("i8'", header) && return npy_values(values, Int64, n, big_endian)
    occursin("i4'", header) && return npy_values(values, Int32, n, big_endian)
    return fail("Unsupported data type in $path. Use 32-bit or 64-bit floating-point numbers or integers.")
end

function npy_values(bytes::Vector{UInt8}, ::Type{T}, n::Int, big_endian::Bool) where {T}
    length(bytes) >= n * sizeof(T) || fail("Incomplete NumPy file")
    raw = collect(reinterpret(T, bytes[1:(n * sizeof(T))]))
    return Float64[big_endian ? ntoh(x) : ltoh(x) for x in raw]
end
