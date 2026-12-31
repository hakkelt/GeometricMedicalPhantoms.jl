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

        @testset "bart extension error" begin
            err = try
                GeometricMedicalPhantomsApp.save_output(joinpath(dir, "bad.cfl"), "cfl", zeros(2, 2); voxel_size = (1.0, 1.0, 1.0), is_slice = true)
                nothing
            catch e
                e
            end
            @test err !== nothing
        end

        @testset "GIF data dimension error" begin
            err = try
                GeometricMedicalPhantomsApp.save_gif(
                    joinpath(dir, "bad.gif"),
                    zeros(16, 16, 8, 5)
                )
                nothing
            catch e
                e
            end
            @test err !== nothing
            msg = string(err)
            @test occursin("3D array", msg)
        end
    end

    @testset "output files" begin
        CLIOutputs.test_outputs(run_cli)
    end

    # Quality assurance tests
    include("test_aqua.jl")
    include("test_jet.jl")
end
