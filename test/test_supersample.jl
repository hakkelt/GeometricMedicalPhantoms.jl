using Test
using GeometricMedicalPhantoms

# Mean over `s`-wide blocks along every dimension.
function block_mean(A, s)
    out = zeros(eltype(A), size(A) .÷ s)
    for I in CartesianIndices(A)
        J = CartesianIndex(ntuple(d -> (I[d] - 1) ÷ s + 1, ndims(A)))
        out[J] += A[I]
    end
    return out ./ s^ndims(A)
end

@testset "Supersampling" begin
    @testset "supersample = 1 is point sampling" begin
        @test create_shepp_logan_phantom(40, 36, :axial; supersample = 1) == create_shepp_logan_phantom(40, 36, :axial)
        @test create_torso_phantom(40, 36, :axial; supersample = 1) == create_torso_phantom(40, 36, :axial)
        @test create_tubes_phantom(40, 36, :axial; supersample = 1) == create_tubes_phantom(40, 36, :axial)
    end

    # The sub-samples of a voxel are the centres of the voxels of an `s` times finer grid, so the
    # supersampled phantom is the block mean of the point-sampled fine one.
    @testset "Equals the block mean of an s times finer phantom" begin
        for s in (2, 3)
            @test create_shepp_logan_phantom(40, 36, :axial; supersample = s, eltype = Float64) ≈
                block_mean(create_shepp_logan_phantom(40s, 36s, :axial; eltype = Float64), s)
            @test create_shepp_logan_phantom(20, 18, 16; supersample = s, eltype = Float64) ≈
                block_mean(create_shepp_logan_phantom(20s, 18s, 16s; eltype = Float64), s)
            torso = create_torso_phantom(40, 36, :axial; supersample = s, eltype = Float64)
            @test torso ≈ block_mean(create_torso_phantom(40s, 36s, :axial; eltype = Float64), s)
            torso3 = create_torso_phantom(16, 14, 12; supersample = s, eltype = Float64)
            @test torso3 ≈ block_mean(create_torso_phantom(16s, 14s, 12s; eltype = Float64), s)
        end
    end

    @testset "Edges get partial-volume values" begin
        point = create_shepp_logan_phantom(64, 64, :axial; intensities = MRISheppLoganIntensities())
        area = create_shepp_logan_phantom(64, 64, :axial; intensities = MRISheppLoganIntensities(), supersample = 4)
        @test length(unique(area)) > 2 * length(unique(point))
        @test sum(area) ≈ sum(point) rtol = 0.05
        tubes = create_tubes_phantom(32, 32, 8; supersample = 2)
        @test size(tubes) == (32, 32, 8)
        stack = create_tubes_phantom(32, 32, :axial; intensities = [TubesIntensities(), TubesIntensities(tube_fillings = [0.2])], supersample = 2)
        @test size(stack) == (32, 32, 2)
    end

    @testset "Argument checks" begin
        @test_throws ArgumentError create_shepp_logan_phantom(16, 16, :axial; supersample = 0)
        @test_throws ArgumentError create_shepp_logan_phantom(16, 16, :axial; intensities = SheppLoganMask(skull = true), supersample = 2)
        @test_throws ArgumentError create_torso_phantom(16, 16, :axial; intensities = TorsoMask(lung = true), supersample = 2)
        masks = [TubesMask(), TubesMask(tube_wall = true)]
        @test_throws "does not apply to a mask" create_tubes_phantom(16, 16, :axial; intensities = masks, supersample = 2)
        @test_throws "does not apply to a mask" create_tubes_phantom(16, 16, 8; intensities = masks, supersample = 2)
        integers = TubesIntensities(outer_cylinder = 1.0, tube_fillings = [2.0, 3.0])
        @test_throws "element type Int16" create_tubes_phantom(16, 16, :axial; intensities = integers, eltype = Int16, supersample = 2)
    end
end
