# Writer for MATLAB 7.3 files with a single array. Such a file is an HDF5 file after a 512-byte MATLAB
# header. The layout follows the HDF5 File Format Specification: superblock version 0, a root group
# with one link, and a contiguous dataset. Addresses are relative to the end of the MATLAB
# header, except for the file size.

const HDF5_UNDEFINED = typemax(UInt64)
const HDF5_SIGNATURE = UInt8[0x89, 0x48, 0x44, 0x46, 0x0d, 0x0a, 0x1a, 0x0a]
const MAT_HEADER_SIZE = 512
const MAT_VERSION = 0x0200 # MATLAB 7.3

# Numbers of children in the nodes of the B-tree. A symbol node has twice as many entries as the leaf value.
const HDF5_LEAF_K = 4
const HDF5_INTERNAL_K = 16

# Sizes in bytes
const HDF5_SUPERBLOCK_SIZE = 96
const HDF5_ROOT_HEADER_SIZE = 40
# Header and first child of the B-tree node (48 bytes used), which has room for 2K children and 2K + 1 keys
const HDF5_BTREE_SIZE = 24 + 8 * (4 * HDF5_INTERNAL_K + 1)
# Header (8 bytes) and entries of 40 bytes
const HDF5_SYMBOL_NODE_SIZE = 8 + 40 * 2 * HDF5_LEAF_K
const HDF5_HEAP_HEADER_SIZE = 32

# Types of object header messages
const HDF5_DATASPACE = 0x0001
const HDF5_DATATYPE = 0x0003
const HDF5_FILL_VALUE = 0x0005
const HDF5_LAYOUT = 0x0008
const HDF5_ATTRIBUTE = 0x000c
const HDF5_SYMBOL_TABLE = 0x0011

# Datatype messages
const HDF5_FLOAT32 = UInt8[0x11, 0x20, 0x1f, 0x00, 4, 0, 0, 0, 0, 0, 32, 0, 23, 8, 0, 23, 127, 0, 0, 0]
const HDF5_UINT8 = UInt8[0x10, 0x00, 0x00, 0x00, 1, 0, 0, 0, 0, 0, 8, 0]
const HDF5_INT32 = UInt8[0x10, 0x08, 0x00, 0x00, 4, 0, 0, 0, 0, 0, 32, 0]
hdf5_string_type(length::Int) = UInt8[0x13, 0x00, 0x00, 0x00, length, 0, 0, 0]

mat_class(::Type{Float32}) = "single"
mat_class(::Type{Bool}) = "logical"
mat_datatype(::Type{Float32}) = HDF5_FLOAT32
mat_datatype(::Type{Bool}) = HDF5_UINT8

pad8!(bytes::Vector{UInt8}) = append!(bytes, zeros(UInt8, mod(-length(bytes), 8)))

function hdf5_message!(header::IOBuffer, type::UInt16, body::Vector{UInt8})
    pad8!(body)
    write_le(header, type, UInt16(length(body)), 0x00, 0x00, 0x00, 0x00)
    write(header, body)
    return nothing
end

function hdf5_attribute!(header::IOBuffer, name::String, datatype::Vector{UInt8}, value::Vector{UInt8})
    name_bytes = push!(collect(codeunits(name)), 0x00)
    scalar = UInt8[0x01, 0, 0, 0, 0, 0, 0, 0]
    io = IOBuffer()
    write_le(io, 0x01, 0x00, UInt16(length(name_bytes)), UInt16(length(datatype)), UInt16(length(scalar)))
    write_all(io, pad8!(name_bytes), pad8!(copy(datatype)), scalar, value)
    hdf5_message!(header, HDF5_ATTRIBUTE, take!(io))
    return nothing
end

function hdf5_dataset_header(data::Array{T}, data_address::UInt64) where {T}
    messages = IOBuffer()
    io = IOBuffer()
    write_le(io, 0x01, UInt8(ndims(data)), 0x00, 0x00, 0x00000000)
    for d in reverse(size(data)) # HDF5 lists the slowest dimension first
        write_le(io, UInt64(d))
    end
    hdf5_message!(messages, HDF5_DATASPACE, take!(io))
    hdf5_message!(messages, HDF5_DATATYPE, copy(mat_datatype(T)))
    hdf5_message!(messages, HDF5_FILL_VALUE, UInt8[0x02, 0x02, 0x02, 0x00]) # no fill value
    write_le(io, 0x03, 0x01, data_address, UInt64(sizeof(data)))
    hdf5_message!(messages, HDF5_LAYOUT, take!(io))
    class = mat_class(T)
    hdf5_attribute!(messages, "MATLAB_class", hdf5_string_type(ncodeunits(class)), collect(codeunits(class)))
    n_messages = 0x0005
    if T === Bool # logical arrays are stored as integers
        hdf5_attribute!(messages, "MATLAB_int_decode", HDF5_INT32, UInt8[1, 0, 0, 0])
        n_messages += 0x0001
    end
    body = take!(messages)
    write_le(io, 0x01, 0x00, n_messages, 0x00000001, UInt32(length(body)), 0x00000000)
    write(io, body)
    return take!(io)
end

function save_mat(path::String, name::String, data::Array)
    link_name = pad8!(push!(collect(codeunits(name)), 0x00))
    root = UInt64(HDF5_SUPERBLOCK_SIZE)
    btree = root + HDF5_ROOT_HEADER_SIZE
    heap = btree + HDF5_BTREE_SIZE
    heap_data = heap + HDF5_HEAP_HEADER_SIZE
    heap_size = UInt64(8 + length(link_name))
    symbols = heap_data + heap_size
    dataset = symbols + HDF5_SYMBOL_NODE_SIZE
    data_start = dataset + length(hdf5_dataset_header(data, UInt64(0)))

    write_file(path) do io
        write_all(io, pad_right("MATLAB 7.3 MAT-file", 116), zeros(UInt8, 8))
        write_le(io, MAT_VERSION)
        write_all(io, "IM", zeros(UInt8, MAT_HEADER_SIZE - 128)) # "IM" marks little-endian files

        # Superblock, which ends with the symbol table entry of the root group
        write_all(io, HDF5_SIGNATURE, UInt8[0, 0, 0, 0, 0, 8, 8, 0])
        write_le(io, UInt16(HDF5_LEAF_K), UInt16(HDF5_INTERNAL_K), 0x00000000)
        file_size = MAT_HEADER_SIZE + data_start + UInt64(sizeof(data)) # the only absolute address
        write_le(io, UInt64(MAT_HEADER_SIZE), HDF5_UNDEFINED, file_size, HDF5_UNDEFINED)
        write_le(io, UInt64(0), root, 0x00000001, 0x00000000, btree, heap)

        # Header of the root group with a symbol table message
        write_le(io, 0x01, 0x00, 0x0001, 0x00000001, UInt32(24), 0x00000000)
        write_le(io, HDF5_SYMBOL_TABLE, 0x0010, 0x00000000, btree, heap)

        # B-tree node with one child
        write(io, "TREE")
        write_le(io, 0x00, 0x00, 0x0001, HDF5_UNDEFINED, HDF5_UNDEFINED, UInt64(0), symbols, UInt64(8))
        write(io, zeros(UInt8, HDF5_BTREE_SIZE - 48))

        # Local heap with the name of the array at offset 8
        write(io, "HEAP")
        write_le(io, 0x00000000, heap_size, UInt64(1), heap_data, UInt64(0))
        write(io, link_name)

        # Symbol node with one entry
        write(io, "SNOD")
        write_le(io, 0x01, 0x00, 0x0001, UInt64(8), dataset)
        write(io, zeros(UInt8, HDF5_SYMBOL_NODE_SIZE - 24))

        write(io, hdf5_dataset_header(data, data_start))
        write(io, data)
    end
    return nothing
end
