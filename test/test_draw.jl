using Test
using GeometricMedicalPhantoms

const AdditiveIntensityValue = GeometricMedicalPhantoms.AdditiveIntensityValue
const MaskingIntensityValue = GeometricMedicalPhantoms.MaskingIntensityValue

@testset "Drawing shapes" begin
    ax = range(-1, 1, length = 21)
    shapes = (
        v -> Ellipsoid(0.1, 0, 0, 0.5, 0.4, 0.3, v),
        v -> SuperEllipsoid(0.1, 0, 0, 0.5, 0.4, 0.3, (2, 2.5, 3), v),
        v -> RotatedEllipsoid(0.1, 0, 0, 0.5, 0.4, 0.3, 0.3, 0, 0, v),
        v -> CylinderZ(0.1, 0, 0, 0.5, 1, v),
        v -> CylinderY(0.1, 0, 0, 0.5, 1, v),
        v -> CylinderX(0.1, 0, 0, 0.5, 1, v),
    )

    @testset "Intensity modes" begin
        for shape in shapes, (size, position) in (((21, 21, 21), ax), ((21, 21), 0.0))
            function drawn(intensity)
                phantom = ones(size)
                @test draw!(phantom, ax, ax, position, shape(intensity)) === nothing
                return phantom
            end
            replaced = drawn(3)
            @test extrema(replaced) == (1, 3)
            @test drawn(MaskingIntensityValue(3)) == replaced
            @test drawn(AdditiveIntensityValue(2)) == replaced
            @test drawn(AdditiveIntensityValue(3)) == replaced .+ (replaced .== 3)
        end
    end

    @testset "Constructors promote the coordinates" begin
        for shape in shapes
            @test shape(1).cx isa Float64
            @test shape(1).cy isa Float64
            @test shape(1).intensity isa Int
        end
        @test Ellipsoid(0, 0, 0, 1, 1, 1, 1.0f0) isa Ellipsoid{Int, Float32}
        @test CylinderZ(0.0f0, 0, 0, 1, 1, true) isa CylinderZ{Float32, Bool}
        @test Ellipsoid{Float32, Float64}(0, 0, 0, 1, 1, 1, 1) isa Ellipsoid{Float32, Float64}
        @test_throws "plane must be" RotatedEllipsoid(0, 0, 0, 1, 1, 1, 0, 0, 0, 1.0, :oblique)
    end
end
