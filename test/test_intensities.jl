using Test
using GeometricMedicalPhantoms

@testset "Intensities and masks" begin
    for (I, mask, n) in ((TissueIntensities, TissueMask, 11), (SheppLoganIntensities, SheppLoganMask, 12))
        first_name, second_name = fieldnames(I)
        @test fieldcount(I) == n
        @test I() isa I{Float64}
        # Values of any type can be combined with the defaults.
        partial = I(; first_name => 1.0f0, second_name => 2)
        @test partial isa I{Float64}
        @test getfield(partial, 1) == 1 && getfield(partial, 2) == 2 && getfield(partial, 3) == getfield(I(), 3)
        @test I((1:n)...) isa I{Int}
        @test I(1.0f0, (2:n)...) isa I{Float32}
        @test I{Float32}() isa I{Float32}

        @test mask() isa I{Bool}
        @test !any(i -> getfield(mask(), i), 1:n)
        @test mask(; second_name => true) == I{Bool}(; second_name => true) == I((i == 2 for i in 1:n)...)
        @test_throws MethodError mask(kidney = true)
    end

    @test SheppLoganIntensities() == CTSheppLoganIntensities()
    @test create_shepp_logan_phantom(16, 16, 16; ti = SheppLoganIntensities()) == create_shepp_logan_phantom(16, 16, 16)

    @test TubesIntensities(outer_cylinder = 1.0f0) isa TubesIntensities{Float64}
    @test TubesIntensities(1.0f0, 0, [1, 2]) isa TubesIntensities{Float32}
    @test TubesIntensities(1.0f0, 0, 1:2).tube_fillings == [1, 2]
    @test TubesMask(tube_fillings = [true]) isa TubesIntensities{Bool}
end
