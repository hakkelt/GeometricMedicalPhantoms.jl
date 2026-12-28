# Writers for 8-bit grayscale images. The first dimension of an image is the vertical one.

# Maps the range of the data to 0-255.
function to_gray(data::AbstractArray{<:Real})
    low, high = Float64.(extrema(data))
    scale = high > low ? 1 / (high - low) : 0.0
    return map(x -> round(UInt8, 255 * clamp((Float64(x) - low) * scale, 0.0, 1.0)), data)
end

rows(image::AbstractMatrix{UInt8}) = vec(permutedims(image))

function png_chunk(io::IO, type::String, body::Vector{UInt8})
    write_all(io, hton(UInt32(length(body))), type, body)
    write(io, hton(crc32(body, crc32(codeunits(type)))))
    return nothing
end

save_png(::String, ::AbstractArray) = fail("PNG output requires a 2D array.")

function save_png(path::String, data::AbstractMatrix)
    image = to_gray(data)
    height, width = size(image)
    # Each row starts with its filter type, 0 for no filter.
    scanlines = vec(vcat(zeros(UInt8, 1, height), permutedims(image)))
    header = IOBuffer()
    write_all(header, hton(UInt32(width)), hton(UInt32(height)), UInt8[8, 0, 0, 0, 0])
    write_file(path) do io
        write(io, UInt8[0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])
        png_chunk(io, "IHDR", take!(header))
        png_chunk(io, "IDAT", transcode(ZlibCompressor, scanlines))
        png_chunk(io, "IEND", UInt8[])
    end
    return nothing
end

save_tiff(path::String, data::AbstractMatrix; plane::Union{Nothing, Symbol} = nothing) =
    write_tiff(path, reshape(to_gray(data), size(data)..., 1))

save_tiff(path::String, data::AbstractArray{<:Real, 3}; plane::Union{Nothing, Symbol} = nothing) =
    write_tiff(path, tiff_frames(to_gray(data), plane))

function save_tiff(path::String, data::AbstractArray{<:Real, 4}; plane::Union{Nothing, Symbol} = nothing)
    gray = to_gray(data)
    volumes = [tiff_frames(gray[:, :, :, t], plane) for t in axes(gray, 4)]
    height, width, n = size(volumes[1])
    frames = Array{UInt8, 3}(undef, height, width, n * length(volumes))
    for (t, volume) in enumerate(volumes)
        frames[:, :, ((t - 1) * n + 1):(t * n)] = volume
    end
    write_tiff(path, frames)
    return nothing
end

# Reorders a volume so that the last dimension runs over the slices of `plane`.
function tiff_frames(volume::Array{UInt8, 3}, plane::Union{Nothing, Symbol})
    plane === :coronal && return permutedims(volume, (1, 3, 2))
    plane === :sagittal && return permutedims(volume, (2, 3, 1))
    return volume
end

const TIFF_SHORT = UInt16(3)
const TIFF_LONG = UInt16(4)
const TIFF_RATIONAL = UInt16(5)

function write_tiff(path::String, frames::Array{UInt8, 3})
    height, width, n = size(frames)
    pixels = height * width
    padding = isodd(pixels) ? 1 : 0 # directories start at even offsets
    n_entries = 13
    directory_size = 2 + 12 * n_entries + 4 + 8
    8 + n * (pixels + padding + directory_size) < typemax(UInt32) || fail("TIFF output is limited to 4 GB.")
    write_file(path) do io
        write(io, "II")
        write_le(io, UInt16(42), UInt32(8 + pixels + padding))
        for frame in axes(frames, 3)
            data_offset = position(io)
            write_all(io, rows(view(frames, :, :, frame)), zeros(UInt8, padding))
            directory_offset = position(io)
            resolution_offset = directory_offset + directory_size - 8
            next = frame == n ? 0 : directory_offset + directory_size + pixels + padding
            write_le(io, UInt16(n_entries))
            for (tag, type, value) in (
                    (254, TIFF_LONG, n > 1 ? 2 : 0), # page of a multi-page image
                    (256, TIFF_LONG, width),
                    (257, TIFF_LONG, height),
                    (258, TIFF_SHORT, 8), # bits per sample
                    (259, TIFF_SHORT, 1), # no compression
                    (262, TIFF_SHORT, 1), # zero is black
                    (273, TIFF_LONG, data_offset),
                    (277, TIFF_SHORT, 1), # samples per pixel
                    (278, TIFF_LONG, height), # rows per strip
                    (279, TIFF_LONG, pixels), # bytes per strip
                    (282, TIFF_RATIONAL, resolution_offset),
                    (283, TIFF_RATIONAL, resolution_offset),
                    (296, TIFF_SHORT, 1), # resolution without a unit
                )
                write_le(io, UInt16(tag), type, UInt32(1), UInt32(value))
            end
            write_le(io, UInt32(next), UInt32(1), UInt32(1))
        end
    end
    return nothing
end

const GIF_FRAME_DELAY = 0x0004 # in 1/100 s

save_gif(::String, data::AbstractArray) =
    fail("GIF output requires a 3D array (x, y, time) or a 4D array (x, y, 1, time). Got a $(ndims(data))D array.")

function save_gif(path::String, data::AbstractArray{<:Real, 4})
    size(data, 3) == 1 ||
        fail("GIF output requires a single slice per frame. Got z-dimension of size $(size(data, 3)).")
    save_gif(path, reshape(data, size(data, 1), size(data, 2), size(data, 4)))
    return nothing
end

function save_gif(path::String, data::AbstractArray{<:Real, 3})
    frames = to_gray(data)
    height, width, _ = size(frames)
    max(height, width) <= typemax(UInt16) || fail("GIF images are limited to 65535 pixels per side.")
    write_file(path) do io
        write(io, "GIF89a")
        write_le(io, UInt16(width), UInt16(height), 0xf7, 0x00, 0x00) # global table of 256 colors
        for level in 0x00:0xff
            write_all(io, level, level, level)
        end
        # Repeat forever
        write_all(io, 0x21, 0xff, 0x0b, "NETSCAPE2.0", 0x03, 0x01, 0x00, 0x00, 0x00)
        for frame in axes(frames, 3)
            write_all(io, 0x21, 0xf9, 0x04, 0x00)
            write_le(io, GIF_FRAME_DELAY, 0x00, 0x00)
            write(io, 0x2c)
            write_le(io, 0x0000, 0x0000, UInt16(width), UInt16(height), 0x00, 0x08)
            codes = gif_lzw(rows(view(frames, :, :, frame)))
            for first in 1:255:length(codes)
                block = codes[first:min(first + 254, end)]
                write_all(io, UInt8(length(block)), block)
            end
            write(io, 0x00)
        end
        write(io, 0x3b)
    end
    return nothing
end

mutable struct BitWriter
    const bytes::Vector{UInt8}
    buffer::UInt32
    n::Int
end

function write_bits!(w::BitWriter, code::Int, width::Int)
    w.buffer |= UInt32(code) << w.n
    w.n += width
    while w.n >= 8
        push!(w.bytes, w.buffer % UInt8)
        w.buffer >>= 8
        w.n -= 8
    end
    return nothing
end

# LZW compression of 8-bit pixels with the variable code length of GIF
function gif_lzw(pixels::Vector{UInt8})
    clear = 256
    stop = 257
    w = BitWriter(UInt8[], 0, 0)
    children = zeros(UInt16, 256, 4096) # code of each known string extended by one pixel, or 0
    next = stop + 1
    width = 9
    write_bits!(w, clear, width)
    prefix = Int(pixels[1])
    for k in 2:length(pixels)
        pixel = Int(pixels[k])
        child = Int(children[pixel + 1, prefix + 1])
        if child != 0
            prefix = child
            continue
        end
        write_bits!(w, prefix, width)
        if next < 4096
            children[pixel + 1, prefix + 1] = next
            next > (1 << width) - 1 && (width += 1)
            next += 1
        else
            write_bits!(w, clear, width)
            fill!(children, 0x0000)
            next = stop + 1
            width = 9
        end
        prefix = pixel
    end
    write_bits!(w, prefix, width)
    # The decoder adds a string for the last code too, which can increase the code length.
    next < 4096 && next > (1 << width) - 1 && (width += 1)
    write_bits!(w, stop, width)
    w.n > 0 && push!(w.bytes, w.buffer % UInt8)
    return w.bytes
end
