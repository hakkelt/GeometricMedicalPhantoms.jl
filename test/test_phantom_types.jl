using Test
using GeometricMedicalPhantoms

@testset "Size and type of the phantoms" begin
    volumes(n) = (lv = fill(100.0, n), rv = fill(100.0, n), la = fill(50.0, n), ra = fill(50.0, n))

    for (args, space) in (((8, 7, 6), (8, 7, 6)), ((8, 7, :axial), (8, 7)), ((8, 7, :coronal), (8, 7)), ((8, 7, :sagittal), (8, 7)))
        N = length(space)
        for (create, mask) in (
                (create_torso_phantom, TorsoMask(body = true)),
                (create_shepp_logan_phantom, SheppLoganMask(skull = true)),
                (create_tubes_phantom, TubesMask(outer_cylinder = true)),
            )
            @test size(@inferred(create(args...))) == space
            @test create(args...) isa Array{Float32, N}
            @test create(args...; eltype = ComplexF64) isa Array{ComplexF64, N}
            @test create(args...; intensities = mask) isa BitArray{N}
            @test size(create(args...; intensities = mask)) == space
        end

        # Motion signals and stacks add a dimension, also with a single frame.
        for n in (1, 3), ti in (TorsoIntensities(), TorsoMask(body = true))
            @test size(create_torso_phantom(args...; intensities = ti, respiratory_signal = fill(2.5, n))) == (space..., n)
            @test size(create_torso_phantom(args...; intensities = ti, cardiac_volumes = volumes(n))) == (space..., n)
        end
        for n in (1, 3)
            @test create_tubes_phantom(args...; intensities = fill(TubesIntensities(), n)) isa Array{Float32, N + 1}
            @test size(create_tubes_phantom(args...; intensities = fill(TubesIntensities(), n))) == (space..., n)
            @test create_tubes_phantom(args...; intensities = fill(TubesMask(), n)) isa BitArray{N + 1}
        end
    end

    @testset "Vectors of tubes intensities" begin
        stack = [TubesIntensities(), TubesIntensities(tube_wall = 1.0)]
        @test create_tubes_phantom(8, 8, 8; intensities = view(stack, 1:2)) == create_tubes_phantom(8, 8, 8; intensities = stack)
        masks = [TubesMask(outer_cylinder = true), TubesMask(tube_wall = true)]
        @test create_tubes_phantom(8, 8, :axial; intensities = view(masks, 1:2)) isa BitArray{3}
    end
end
