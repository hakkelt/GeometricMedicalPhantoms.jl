using Test
using JSON3
using NPZ

using GeometricMedicalPhantomsApp
using TiffImages: TiffImages

include("cli_outputs.jl")

function run_cli(args)
    return GeometricMedicalPhantomsApp.main(args)
end

@testset "geomphantoms CLI" begin
    mktempdir() do dir
        @testset "fov is accepted and affects shepp-logan geometry" begin
            out_default = joinpath(dir, "shepp_default_fov.npy")
            out_large = joinpath(dir, "shepp_large_fov.npy")

            @test run_cli(["phantom", "shepp-logan", "--size", "64,64", "--plane", "axial", "--out", out_default]) == 0
            @test run_cli(["phantom", "shepp-logan", "--size", "64,64", "--fov", "40,40", "--plane", "axial", "--out", out_large]) == 0

            default_data = NPZ.npzread(out_default)["phantom"]
            large_data = NPZ.npzread(out_large)["phantom"]

            @test sum(abs.(large_data)) < sum(abs.(default_data))

            meta = JSON3.read(read(out_large * ".json", String))
            @test collect(meta["fov"]) == [40.0, 40.0]
        end

        @testset "save_tiff 4D plane orientation" begin
            out_axial = joinpath(dir, "stack_axial.tif")
            out_coronal = joinpath(dir, "stack_coronal.tif")
            out_sagittal = joinpath(dir, "stack_sagittal.tif")

            nx, ny, nz, nt = 6, 5, 4, 3
            data = reshape(collect(Float32, 1:(nx * ny * nz * nt)), nx, ny, nz, nt)

            GeometricMedicalPhantomsApp.save_tiff(out_axial, data; plane = :axial)
            GeometricMedicalPhantomsApp.save_tiff(out_coronal, data; plane = :coronal)
            GeometricMedicalPhantomsApp.save_tiff(out_sagittal, data; plane = :sagittal)

            img_axial = TiffImages.load(out_axial)
            img_coronal = TiffImages.load(out_coronal)
            img_sagittal = TiffImages.load(out_sagittal)

            @test size(img_axial) == (nx, ny, nz * nt)
            @test size(img_coronal) == (nx, nz, ny * nt)
            @test size(img_sagittal) == (ny, nz, nx * nt)
        end

        @testset "no incomplete file after an error" begin
            incomplete = joinpath(dir, "incomplete.npy")
            @test_throws "no space" GeometricMedicalPhantomsApp.write_file(io -> (write(io, "data"); error("no space")), incomplete)
            @test !isfile(incomplete)
            link = joinpath(dir, "link.npy")
            symlink(incomplete, link)
            @test_throws "no space" GeometricMedicalPhantomsApp.write_file(io -> (write(io, "data"); error("no space")), link)
            @test islink(link) && !isfile(incomplete)
            # Too large data do not touch an existing file.
            write(incomplete, "data")
            @test_throws "limited to 4 GB" GeometricMedicalPhantomsApp.save_output(incomplete, "npy", Array{Float32}(undef, 2^10, 2^10, 2^10); voxel_size = (1.0, 1.0, 1.0), is_slice = false)
            @test read(incomplete, String) == "data"
        end

        @testset "format inference" begin
            fmt = GeometricMedicalPhantomsApp.resolve_format(nothing, joinpath(dir, "image.nii.gz"))
            @test fmt == "nifti"
        end

        @testset "unsupported data and paths" begin
            save(name, format, data) = GeometricMedicalPhantomsApp.save_output(
                joinpath(dir, name), format, data; voxel_size = (1.0, 1.0, 1.0), is_slice = true
            )
            @test_throws "without extension" save("bad.cfl", "cfl", zeros(2, 2))
            @test_throws "3D array" save("bad.gif", "gif", zeros(16, 16, 8, 5))
            @test_throws "2D array" save("bad.png", "png", zeros(16, 16, 8))
        end

        @testset "GIF with many different pixel sequences" begin
            # Noise fills the table of the compression, which has at most 4096 codes.
            data = Float32[mod(43758.5453 * sin(12.9898 * i + 78.233 * j + k), 1) for i in 1:150, j in 1:130, k in 1:2]
            out = joinpath(dir, "noise.gif")
            GeometricMedicalPhantomsApp.save_gif(out, data)
            @test CLIOutputs.same_image(CLIOutputs.read_gif(out), data)
        end

        @testset "signal files that cannot be read" begin
            values = [2.4, 2.5, 2.75, 2.6]
            npy = CLIOutputs.npy_bytes("<f8", values)
            npz = CLIOutputs.zip64_archive(("signal.npy" => npy,))
            for (name, bytes, message) in (
                    ("half.npy", CLIOutputs.npy_bytes("<f2", Float16.(values)), "Unsupported data type"),
                    ("matrix.npy", CLIOutputs.npy_bytes("<f8", values; shape = "(2, 2)"), "must be one-dimensional"),
                    ("short.npy", b"text", "Not a NumPy file"),
                    ("text.npy", codeunits("a long line of text "^4), "Not a NumPy file"),
                    ("header.npy", npy[1:40], "Incomplete NumPy file"),
                    ("values.npy", npy[1:(end - 1)], "Incomplete NumPy file"),
                    ("incomplete.npz", npz[1:100], "Incomplete NPZ archive"),
                )
                file = joinpath(dir, name)
                write(file, bytes)
                @test_throws message GeometricMedicalPhantomsApp.load_signal_vector(file)
            end
            @test_throws "Unsupported respiratory signal format: .txt" GeometricMedicalPhantomsApp.load_signal_vector("signal.txt")
            @test_throws "Unsupported cardiac signal format: .npy" GeometricMedicalPhantomsApp.load_cardiac_volumes("volumes.npy")
        end

        @testset "messages of exceptions" begin
            failed_task = try
                wait(Threads.@spawn throw(ArgumentError("wrong value")))
            catch e
                e
            end
            @test GeometricMedicalPhantomsApp.error_message(failed_task) == "wrong value"
            @test GeometricMedicalPhantomsApp.error_message(BoundsError()) == "unexpected BoundsError"
        end
    end

    @testset "output files" begin
        CLIOutputs.test_outputs(run_cli)
    end

    # Quality assurance tests
    include("test_aqua.jl")
    include("test_jet.jl")
end
