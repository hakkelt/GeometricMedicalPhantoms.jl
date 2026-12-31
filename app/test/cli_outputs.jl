# Checks of the files written by the command-line app. They run on the `main` function (runtests.jl) and on the
# compiled executable (test_compiled_binary.jl).
module CLIOutputs

using BartIO: BartIO
using CodecZlib: DeflateCompressor
using GeometricMedicalPhantoms
using JSON3: JSON3
using MAT: MAT
using NIfTI: NIfTI
using NPZ: NPZ
using PNGFiles: PNGFiles
using Test
using TiffImages: TiffImages

read_phantom(path) = NPZ.npzread(path)["phantom"]

gray_levels(image) = round.(Int, 255 .* Float64.(image))

function expected_levels(data)
    low, high = extrema(data)
    return 255 .* (Float64.(data) .- low) ./ (high - low)
end

# Equal up to the rounding to 8 bits
same_image(levels, data) = size(levels) == size(data) && maximum(abs.(levels .- expected_levels(data))) <= 0.51

# Decodes the frames of a GIF file with a global color table, in which the frames cover the entire image.
function read_gif(path)
    bytes = read(path)
    @assert String(bytes[1:6]) == "GIF89a"
    u16(i) = Int(bytes[i]) | Int(bytes[i + 1]) << 8
    width, height = u16(7), u16(9)
    n_colors = 2 << (bytes[11] & 0x07)
    palette = Int.(bytes[14:3:(13 + 3 * n_colors)])
    frames = Matrix{Int}[]
    i = 14 + 3 * n_colors
    # Data of consecutive sub-blocks starting at `i`, and the index after them
    function sub_blocks(i)
        data = UInt8[]
        while bytes[i] != 0
            append!(data, bytes[(i + 1):(i + bytes[i])])
            i += bytes[i] + 1
        end
        return data, i + 1
    end
    while bytes[i] != 0x3b
        if bytes[i] == 0x21
            _, i = sub_blocks(i + 2)
        else
            @assert bytes[i] == 0x2c
            data, next = sub_blocks(i + 11)
            indices = decode_lzw(data, Int(bytes[i + 10]))
            push!(frames, permutedims(reshape(palette[indices .+ 1], width, height)))
            i = next
        end
    end
    return cat(frames...; dims = 3)
end

function decode_lzw(data, min_size)
    clear = 1 << min_size
    table = Vector{Int}[]
    output = Int[]
    code_size = min_size + 1
    previous = Int[]
    bit = 0
    while true
        code = sum(Int(data[(bit + k) >> 3 + 1] >> ((bit + k) & 7) & 1) << k for k in 0:(code_size - 1))
        bit += code_size
        code == clear + 1 && return output
        if code == clear
            table = [k < clear ? [k] : Int[] for k in 0:(clear + 1)]
            code_size = min_size + 1
            previous = Int[]
            continue
        end
        entry = code < length(table) ? table[code + 1] : [previous; previous[1]]
        append!(output, entry)
        isempty(previous) || length(table) == 4096 || push!(table, [previous; entry[1]])
        length(table) == 1 << code_size && code_size < 12 && (code_size += 1)
        previous = entry
    end
    return
end

# Bytes of an NPY file with a given element type, such as "<f4"
function npy_bytes(descr, values; shape = "($(length(values)),)")
    header = "{'descr': '$descr', 'fortran_order': False, 'shape': $shape, }\n"
    size = htol(UInt16(ncodeunits(header)))
    order = startswith(descr, '>') ? hton : htol
    return [b"\x93NUMPY\x01\x00"; reinterpret(UInt8, [size]); codeunits(header); reinterpret(UInt8, order.(values))]
end

# Bytes of an NPZ archive with the sizes in ZIP64 extra fields, as `numpy.savez` writes them. The central directory
# has no entries, because the app reads only the members.
function zip64_archive(members; deflate = false)
    io = IOBuffer()
    put(xs...) = foreach(x -> write(io, htol(x)), xs)
    for (name, content) in members
        # Signature, version, flags, method, time and date
        put(0x04034b50, UInt16(45), 0x0000, deflate ? 0x0008 : 0x0000, 0x0000, 0x0021)
        # Checksum (the app does not read it), sizes, and lengths of the name and the extra field
        put(0x00000000, typemax(UInt32), typemax(UInt32), UInt16(ncodeunits(name)), UInt16(20))
        write(io, name)
        stored = deflate ? transcode(DeflateCompressor, content) : content
        put(0x0001, UInt16(16), UInt64(length(content)), UInt64(length(stored)))
        write(io, stored)
    end
    start = UInt32(position(io))
    # End of the central directory: signature, disks, numbers of entries, size, start, and length of the comment
    put(0x06054b50, 0x0000, 0x0000, 0x0000, 0x0000, 0x00000000, start, 0x0000)
    return take!(io)
end

# `run_cli` takes the vector of arguments and returns the exit code.
function test_outputs(run_cli)
    mktempdir() do dir
        path(name) = joinpath(dir, name)
        phantom(args...) = run_cli(String["phantom", args..., "--no-meta"])

        @testset "formats" begin
            slice = create_torso_phantom(12, 10, :coronal)
            volume = create_torso_phantom(12, 10, 8)
            mask = create_torso_phantom(12, 10, 8; intensities = TorsoMask(heart = true))
            mask_args = ["--mask", """{"heart": true}"""]
            # The default field of view is 30 cm.
            for (name, size, data, extra, voxel_size) in (
                    ("slice", "12,10", slice, ["--plane", "coronal"], [25, 30]),
                    ("volume", "12,10,8", volume, String[], [25, 30, 37.5]),
                    ("mask", "12,10,8", mask, mask_args, [25, 30, 37.5]),
                )
                run(ext, args...) = phantom("torso", "--size", size, "--out", path(name * ext), extra..., args...)

                @test run(".npy") == 0
                @test read_phantom(path(name * ".npy")) == data
                @test eltype(read_phantom(path(name * ".npy"))) == eltype(data)

                @test run(".mat") == 0
                @test MAT.matread(path(name * ".mat"))["phantom"] == data

                for ext in (".nii", ".nii.gz")
                    @test run(ext) == 0
                    volume = NIfTI.niread(path(name * ext))
                    @test volume.raw == data
                    @test collect(NIfTI.voxel_size(volume.header)) ≈ voxel_size
                end

                @test run("", "--format", "cfl") == 0
                # The reader drops trailing dimensions of size 1.
                @test reshape(BartIO.read_cfl(path(name)), Base.size(data)) == data

                @test run(".tif") == 0
                frames = reshape(data, Base.size(data, 1), Base.size(data, 2), :)
                @test same_image(reshape(gray_levels(TiffImages.load(path(name * ".tif"))), Base.size(frames)), frames)
            end
            @test phantom("shepp-logan", "--size", "12,10", "--intensity", "mri", "--out", path("slice.png")) == 0
            expected = create_shepp_logan_phantom(12, 10, :axial; intensities = MRISheppLoganIntensities())
            @test same_image(gray_levels(PNGFiles.load(path("slice.png"))), expected)
            @test phantom("shepp-logan", "--size", "12,10,8", "--fov", "20,18,16", "--out", path("volume.npy")) == 0
            @test read_phantom(path("volume.npy")) ==
                create_shepp_logan_phantom(12, 10, 8; fov = (20, 18, 16), intensities = CTSheppLoganIntensities())
            # Static slices of the torso have no time dimension.
            torso = create_torso_phantom(12, 10, :axial)
            for name in ("torso.png", "torso.gif")
                @test phantom("torso", "--size", "12,10", "--out", path(name)) == 0
            end
            @test same_image(gray_levels(PNGFiles.load(path("torso.png"))), torso)
            @test same_image(read_gif(path("torso.gif"))[:, :, 1], torso)
        end

        @testset "plane of TIFF frames" begin
            for (plane, order) in (("axial", (1, 2, 3)), ("coronal", (1, 3, 2)), ("sagittal", (2, 3, 1)))
                out = path("$plane.tif")
                @test phantom("torso", "--size", "9,7,5", "--plane", plane, "--out", out) == 0
                data = permutedims(create_torso_phantom(9, 7, 5)[:, :, :, 1], order)
                @test same_image(gray_levels(TiffImages.load(out)), data)
            end
        end

        @testset "motion" begin
            signal(type, out) = run_cli(["signals", type, "--duration", "1", "--fs", "12", "--out", path(out)])
            for out in ("resp.csv", "resp.json", "resp.npy")
                @test signal("respiratory", out) == 0
            end
            for out in ("cardiac.csv", "cardiac.json")
                @test signal("cardiac", out) == 0
            end
            t, respiratory = generate_respiratory_signal(1.0, 12.0; respiratory_rate = 15.0)
            _, volumes = generate_cardiac_signals(1.0, 12.0; heart_rate = 70.0)
            @test NPZ.npzread(path("resp.npy")) == Dict("t" => collect(t), "signal" => respiratory)
            @test JSON3.read(read(path("cardiac.json"), String)).lv == volumes.lv

            expected = create_torso_phantom(64, 48, :coronal; respiratory_signal = respiratory, cardiac_volumes = volumes)
            for (resp, cardiac) in (("resp.csv", "cardiac.csv"), ("resp.json", "cardiac.json"), ("resp.npy", "cardiac.json"))
                args = ["--resp-signal", path(resp), "--cardiac-signal", path(cardiac)]
                @test phantom("torso", "--size", "64,48", "--plane", "coronal", "--out", path("motion.npy"), args...) == 0
                @test read_phantom(path("motion.npy")) == expected
            end
            args = ["--resp-signal", path("resp.csv"), "--cardiac-signal", path("cardiac.csv")]
            @test phantom("torso", "--size", "64,48", "--plane", "coronal", "--out", path("motion.gif"), args...) == 0
            @test same_image(read_gif(path("motion.gif")), expected)
            @test phantom("torso", "--size", "64,48", "--plane", "coronal", "--out", path("motion.tif"), args...) == 0
            @test same_image(gray_levels(TiffImages.load(path("motion.tif"))), expected)
            # The time is the fourth dimension of NIfTI files, also for slices.
            @test phantom("torso", "--size", "64,48", "--plane", "coronal", "--out", path("motion.nii"), args...) == 0
            @test NIfTI.niread(path("motion.nii")).raw == reshape(expected, 64, 48, 1, :)
            @test phantom("torso", "--size", "12,10,8", "--out", path("motion_3d.nii"), args...) == 0
            volume = create_torso_phantom(12, 10, 8; respiratory_signal = respiratory, cardiac_volumes = volumes)
            @test NIfTI.niread(path("motion_3d.nii")).raw == volume
        end

        @testset "signal files of other programs" begin
            signal = [2.4, 2.5, 2.75, 2.6]
            t = [0.0, 0.25, 0.5, 0.75]
            rows = ["$a,$b" for (a, b) in zip(t, signal)]
            write(path("header.csv"), join(["t,signal"; rows], "\r\n"), "\r\n")
            write(path("no_header.csv"), join(rows, "\r\n"))
            write(path("column.csv"), join(signal, "\n"))
            write(path("pretty.json"), "{\r\n  \"signal\": [\r\n    24e-1, 2.5, 2.75E0,\r\n 2.6]\r\n}\r\n")
            NPZ.npzwrite(path("array.npy"), signal)
            NPZ.npzwrite(path("archive.npz"), Dict("t" => t, "signal" => signal))
            expected = create_torso_phantom(20, 16, :axial; respiratory_signal = signal)
            for file in ("header.csv", "no_header.csv", "column.csv", "pretty.json", "array.npy", "archive.npz")
                @test phantom("torso", "--size", "20,16", "--resp-signal", path(file), "--out", path("other.npy")) == 0
                @test read_phantom(path("other.npy")) == expected
            end

            # Element types and archives of NumPy
            whole_signal = [2, 3, 2, 4]
            whole_expected = create_torso_phantom(20, 16, :axial; respiratory_signal = Float64.(whole_signal))
            files = [
                "$(replace(descr, '<' => 'l', '>' => 'b')).npy" => npy_bytes(descr, T.(whole_signal)) for (descr, T) in
                    (("<f8", Float64), ("<f4", Float32), ("<i8", Int64), ("<i4", Int32), (">f8", Float64), (">i4", Int32))
            ]
            members = ("signal.npy" => npy_bytes("<f8", Float64.(whole_signal)), "t.npy" => npy_bytes("<f8", zeros(4)))
            push!(files, "zip64.npz" => zip64_archive(members), "compressed.npz" => zip64_archive(members; deflate = true))
            for (file, bytes) in files
                write(path(file), bytes)
                @test phantom("torso", "--size", "20,16", "--resp-signal", path(file), "--out", path("other.npy")) == 0
                @test read_phantom(path("other.npy")) == whole_expected
            end

            volumes = (; lv = [130.0, 100.0], rv = [140.0, 110.0], la = [40.0, 50.0], ra = [41.0, 51.0])
            write(path("volumes.csv"), "t,lv,rv,la,ra\r\n0,130,140,40,41\r\n1,100,110,50,51\r\n")
            write(path("volumes_only.csv"), "130,140,40,41\n100,110,50,51\n")
            for file in ("volumes.csv", "volumes_only.csv")
                args = ["--cardiac-signal", path(file)]
                @test phantom("torso", "--size", "20,16", "--out", path("other.npy"), args...) == 0
                @test read_phantom(path("other.npy")) == create_torso_phantom(20, 16, :axial; cardiac_volumes = volumes)
            end
        end

        @testset "JSON options" begin
            intensities = [
                TubesIntensities(outer_cylinder = 0.3, tube_fillings = [0.2, 0.4, 0.6, 0.8, 1.0]),
                TubesIntensities(outer_cylinder = 0.5, tube_fillings = [0.1, 0.3, 0.5, 0.7, 0.9]),
            ]
            json(ti) = JSON3.write((; ti.outer_cylinder, ti.tube_fillings))
            out = path("tubes.npy")
            @test phantom("tubes", "--size", "24,20", "--intensity", json(intensities[1]), "--out", out) == 0
            @test read_phantom(out) == create_tubes_phantom(24, 20, :axial; intensities = intensities[1])

            write(path("stack.json"), string("[", join(json.(intensities), ","), "]"))
            @test phantom("tubes", "--size", "24,20,6", "--stack", path("stack.json"), "--out", out) == 0
            @test read_phantom(out) == create_tubes_phantom(24, 20, 6; intensities)

            # MATLAB writes vectors with one element as numbers.
            @test phantom("tubes", "--size", "24,20", "--intensity", """{"tube_fillings": 0.7}""", "--out", out) == 0
            @test read_phantom(out) == create_tubes_phantom(24, 20, :axial; intensities = TubesIntensities(tube_fillings = [0.7]))
            write(path("one_resp.json"), "2.5")
            write(path("one_cardiac.json"), """{"lv": 130, "rv": 140, "la": 40, "ra": 41}""")
            args = ["--resp-signal", path("one_resp.json"), "--cardiac-signal", path("one_cardiac.json")]
            @test phantom("torso", "--size", "24,20", "--out", out, args...) == 0
            volumes = (; lv = [130.0], rv = [140.0], la = [40.0], ra = [41.0])
            @test read_phantom(out) ==
                create_torso_phantom(24, 20, :axial; respiratory_signal = [2.5], cardiac_volumes = volumes)

            @test phantom("torso", "--size", "24,20", "--mask", """{"heart": 1, "lung": 0}""", "--out", out) == 0
            @test read_phantom(out) == create_torso_phantom(24, 20, :axial; intensities = TorsoMask(heart = true))

            # The mask selects only the given parts.
            for (mask, ti) in (
                    ("""{"tube_wall": true}""", TubesMask(tube_wall = true)),
                    ("""{"tube_fillings": [false, 1, 0]}""", TubesMask(tube_fillings = [false, true, false])),
                    ("""{"tube_fillings": true}""", TubesMask(tube_fillings = [true])),
                    ("{}", TubesMask()),
                )
                @test phantom("tubes", "--size", "24,20,6", "--mask", mask, "--out", out) == 0
                @test read_phantom(out) == create_tubes_phantom(24, 20, 6; intensities = ti)
                @test eltype(read_phantom(out)) == Bool
            end
            @test phantom("tubes", "--size", "24,20", "--mask", """{"outer_cylinder": true}""", "--out", path("m.mat")) == 0
            @test MAT.matread(path("m.mat"))["phantom"] ==
                create_tubes_phantom(24, 20, :axial; intensities = TubesMask(outer_cylinder = true))
            @test phantom("shepp-logan", "--size", "24,20", "--mask", """{"skull": true}""", "--out", out) == 0
            @test read_phantom(out) == create_shepp_logan_phantom(24, 20, :axial; intensities = SheppLoganMask(skull = true))

            @test phantom("tubes", "--size", "24,20", "--geometry", """{"outer_radius": 0.3}""", "--out", out) == 0
            @test read_phantom(out) == create_tubes_phantom(24, 20, :axial; geometry = TubesGeometry(outer_radius = 0.3))
        end

        @testset "options" begin
            out = path("options.npy")
            @test run_cli(["phantom", "shepp-logan", "--size=12,10", "--slice-position", "-2.5", "--out", out]) == 0
            @test read_phantom(out) ==
                create_shepp_logan_phantom(12, 10, :axial; slice_position = -2.5, intensities = CTSheppLoganIntensities())
            meta = JSON3.read(read(out * ".json", String))
            @test meta.type == "shepp-logan"
            @test meta.size == [12, 10]
            @test occursin(r"^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d$", meta.timestamp)
            @test meta.slice_position == -2.5
            @test meta.fov == [20, 20]
            @test meta.plane == "axial"
            @test meta.intensity === nothing
            intensity = """{"tube_wall": 0.5}"""
            @test run_cli(["phantom", "tubes", "--size", "8,6,4", "--fov", "4,3,2", "--intensity", intensity, "--out", path("t.nii")]) == 0
            @test NIfTI.voxel_size(NIfTI.niread(path("t.nii")).header) == (5, 5, 5)
            volume_meta = JSON3.read(read(path("t.nii.json"), String))
            @test volume_meta.fov == [4, 3, 2]
            @test volume_meta.intensity == intensity
            @test volume_meta.plane === volume_meta.slice_position === volume_meta.mask === volume_meta.resp_signal === nothing
            @test meta.output == out
            @test meta.package_version == string(pkgversion(GeometricMedicalPhantoms))

            @test run_cli(["info"]) == 0
            @test run_cli(["phantom", "--help"]) == 0
            @test run_cli(["phantom", "-h"]) == 0
            @test run_cli(String[]) == 0

            torso(args...) = ["phantom", "torso", "--size", "12,10", "--out", path("bad.npy"), args...]
            # The command line does not match the options.
            for args in (
                    ["nope"],
                    ["phantom", "nope", "--size", "12,10", "--out", path("bad.npy")],
                    ["phantom", "torso", "--size", "12,10"],
                    torso("--bogus", "1"),
                    torso("--slice-position", "a"),
                    torso("--plane", "oblique"),
                    torso("--format", "bmp"),
                )
                @test run_cli(args) == 2
            end
            # The options have values that do not work.
            for args in (
                    ["phantom", "torso", "--size", "12", "--out", path("bad.npy")],
                    ["phantom", "torso", "--size", "12.5,10", "--out", path("bad.npy")],
                    ["phantom", "torso", "--size", "12,10,8", "--slice-position", "1", "--out", path("bad.npy")],
                    ["phantom", "torso", "--size", "12,10", "--out", path("bad.xyz")],
                    ["phantom", "torso", "--size", "12,10,8", "--out", path("bad.gif")],
                    ["phantom", "tubes", "--size", "12,10,8", "--out", path("bad.gif")],
                    ["phantom", "torso", "--size", "12,10,8", "--out", path("bad.png")],
                    torso("--fov", "30,30,30"),
                    torso("--mask", """{"nope": true}"""),
                    torso("--mask", """{"heart": null}"""),
                    torso("--mask", """{"heart": 2}"""),
                    torso("--mask", "[1]"),
                    torso("--mask", "{"),
                    torso("--mask", """{"heart": true} x"""),
                    torso("--intensity", """{"lung": "a"}"""),
                    torso("--resp-signal", path("missing.json")),
                    torso("--geometry", "{}"),
                    torso("--stack", "[{}]"),
                    torso("--mask", "{}", "--intensity", "{}"),
                    ["phantom", "tubes", "--size", "12,10", "--mask", "{}", "--stack", "[{}]", "--out", path("bad.npy")],
                    ["phantom", "tubes", "--size", "12,10", "--intensity", "{}", "--stack", "[{}]", "--out", path("bad.npy")],
                    ["phantom", "tubes", "--size", "12,10", "--mask", """{"tube_fillings": 2}""", "--out", path("bad.npy")],
                    ["phantom", "tubes", "--size", "12,10", "--mask", """{"tube_fillings": "a"}""", "--out", path("bad.npy")],
                    ["phantom", "shepp-logan", "--size", "12,10", "--resp-signal", "[2.5]", "--out", path("bad.npy")],
                )
                @test run_cli(args) == 1
            end
            @test !isfile(path("bad.npy"))
            @test !isfile(path("bad.gif"))
            @test !isfile(path("bad.png"))
        end
    end
    return nothing
end

end
