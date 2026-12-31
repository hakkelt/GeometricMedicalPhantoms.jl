# NumPy arrays are written as an uncompressed ZIP archive (NPZ) with one NPY member per array.

# Signatures and constants of the ZIP format
const ZIP_LOCAL_HEADER = 0x04034b50
const ZIP_DIRECTORY_ENTRY = 0x02014b50
const ZIP_END_OF_DIRECTORY = 0x06054b50
const ZIP_LOCAL_HEADER_SIZE = 30 # without the name and the extra field
const ZIP_VERSION = UInt16(20) # version 2.0 of the specification
const ZIP_STORED = 0x0000
const ZIP_DEFLATED = 0x0008
const ZIP_SIZES_FOLLOW_DATA = 0x0008 # flag
const ZIP_TIME = 0x0000 # 00:00
const ZIP_DATE = 0x0021 # 1980-01-01, the earliest date
const ZIP_SIZE_LIMIT = typemax(UInt32) - 4096 # leaves space for the headers and the directory

const NPY_MAGIC = UInt8[0x93, 0x4e, 0x55, 0x4d, 0x50, 0x59] # "\x93NUMPY"
const NPY_PREAMBLE_SIZE = 10 # magic string, version and header length of version 1.0
const NPY_ALIGNMENT = 64 # the data starts at a multiple of this

npy_type(::Type{Bool}) = "|b1"
npy_type(::Type{Float32}) = "<f4"
npy_type(::Type{Float64}) = "<f8"

function npy_header(data::Array{T}) where {T}
    shape = string("(", join(size(data), ", "), ndims(data) == 1 ? ",)" : ")")
    dict = string("{'descr': '", npy_type(T), "', 'fortran_order': True, 'shape': ", shape, ", }")
    # The header ends with a line feed.
    size_with_dict = NPY_PREAMBLE_SIZE + ncodeunits(dict) + 1
    padding = NPY_ALIGNMENT * cld(size_with_dict, NPY_ALIGNMENT) - size_with_dict
    padded = string(pad_right(dict, ncodeunits(dict) + padding), "\n")
    io = IOBuffer()
    write_all(io, NPY_MAGIC, 0x01, 0x00) # version 1.0
    write_le(io, UInt16(ncodeunits(padded)))
    write(io, padded)
    return take!(io)
end

# All arrays must have the same type.
function save_npz(path::String, arrays::NamedTuple)
    sum(sizeof, values(arrays)) < ZIP_SIZE_LIMIT ||
        fail("NPY output is limited to 4 GB. Use the mat, cfl or nifti format instead.")
    write_file(path) do io
        directory = IOBuffer()
        for (name, data) in zip(keys(arrays), values(arrays))
            member = string(name, ".npy")
            header = npy_header(data)
            bytes = length(header) + sizeof(data)
            offset = position(io)
            crc = crc32(as_bytes(data), crc32(header))
            write_le(io, ZIP_LOCAL_HEADER, ZIP_VERSION)
            for target in (io, directory)
                if target === directory
                    write_le(target, ZIP_DIRECTORY_ENTRY, ZIP_VERSION, ZIP_VERSION)
                end
                flags = 0x0000
                write_le(target, flags, ZIP_STORED, ZIP_TIME, ZIP_DATE, crc, UInt32(bytes), UInt32(bytes))
                write_le(target, UInt16(ncodeunits(member)), 0x0000) # no extra field
            end
            write_all(io, member, header)
            write(io, data)
            # No comment, first disk, no attributes
            write_le(directory, 0x0000, 0x0000, 0x0000, 0x00000000, UInt32(offset))
            write(directory, member)
        end
        n = UInt16(length(arrays))
        entries = take!(directory)
        start = UInt32(position(io))
        write(io, entries)
        # One disk, no comment
        write_le(io, ZIP_END_OF_DIRECTORY, 0x0000, 0x0000, n, n, UInt32(length(entries)), start, 0x0000)
    end
    return nothing
end

read_le(data::Vector{UInt8}, ::Type{T}, position::Int) where {T} =
    ltoh(reinterpret(T, data[position:(position + sizeof(T) - 1)])[1])

# Reads a one-dimensional signal from an NPY file, or from the member "signal" (or else the last
# member) of an NPZ archive.
function read_npy_signal(path::String)
    data = read(path)
    length(data) > ZIP_LOCAL_HEADER_SIZE || fail("Not a NumPy file: $path")
    read_le(data, UInt32, 1) == ZIP_LOCAL_HEADER || return parse_npy(data, path)

    member = UInt8[]
    position = 1
    while position + ZIP_LOCAL_HEADER_SIZE <= length(data) && read_le(data, UInt32, position) == ZIP_LOCAL_HEADER
        flags = read_le(data, UInt16, position + 6)
        method = read_le(data, UInt16, position + 8)
        method in (ZIP_STORED, ZIP_DEFLATED) && flags & ZIP_SIZES_FOLLOW_DATA == 0 || fail("Unsupported kind of NPZ archive: $path")
        bytes = Int(read_le(data, UInt32, position + 18))
        name_length = Int(read_le(data, UInt16, position + 26))
        extra_length = Int(read_le(data, UInt16, position + 28))
        name_start = position + ZIP_LOCAL_HEADER_SIZE
        extra_start = name_start + name_length
        name = String(data[name_start:(extra_start - 1)])
        # numpy.savez stores the sizes in a ZIP64 extra field: the identifier and the length of the field
        # (4 bytes), the uncompressed size (8 bytes) and the compressed size.
        if bytes == typemax(UInt32)
            bytes = Int(read_le(data, UInt64, extra_start + 12))
        end
        start = extra_start + extra_length
        position = start + bytes
        position <= length(data) || fail("Incomplete NPZ archive: $path")
        member = data[start:(position - 1)]
        if method == ZIP_DEFLATED
            member = transcode(DeflateDecompressor, member)
        end
        name == "signal.npy" && break
    end
    return parse_npy(member, path)
end

function parse_npy(data::Vector{UInt8}, path::String)
    if length(data) < 12 || data[1:6] != NPY_MAGIC
        fail("Not a NumPy file: $path")
    end
    # After the magic string and the version (2 bytes), the header length has 2 bytes in version 1 and 4
    # bytes in later versions.
    version1 = data[7] == 0x01
    header_length = version1 ? Int(read_le(data, UInt16, 9)) : Int(read_le(data, UInt32, 9))
    header_start = version1 ? 11 : 13
    header_start + header_length - 1 <= length(data) || fail("Incomplete NumPy file")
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
