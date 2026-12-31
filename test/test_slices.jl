module TestSlices

using GeometricMedicalPhantoms
using GeometricMedicalPhantoms: DrawContext2D, DrawContext3D, draw_shape!
using Test

include("shapes.jl")

@testset "Slices of the shapes match the volume" begin
    x, y, z = range(-1, 1, 21), range(-0.9, 1, 24), range(-1, 0.8, 27)
    @testset "$(nameof(typeof(shape)))" for shape in SHAPES
        volume = zeros(length(x), length(y), length(z))
        draw_shape!(DrawContext3D(volume, x, y, z), shape)
        @test 0 < count(!iszero, volume) < length(volume)
        slice(plane, ax_1, ax_2, position) =
            (image = zeros(length(ax_1), length(ax_2)); draw_shape!(DrawContext2D{plane}(image, ax_1, ax_2, position), shape); image)
        @test all(k -> slice(:axial, x, y, z[k]) == volume[:, :, k], eachindex(z))
        @test all(j -> slice(:coronal, x, z, y[j]) == volume[:, j, :], eachindex(y))
        @test all(i -> slice(:sagittal, y, z, x[i]) == volume[i, :, :], eachindex(x))
    end
end

@testset "Shapes beside the slice draw nothing" begin
    near, far = range(-1, 1, 21), range(5, 6, 21)
    # The slices are at the centers of the shapes.
    centers = (axial = 0.05, coronal = -0.15, sagittal = 0.1)
    @testset "$(nameof(typeof(shape))), $plane" for shape in SHAPES, (plane, center) in pairs(centers)
        function drawn(ax_1, ax_2)
            image = zeros(length(ax_1), length(ax_2))
            draw_shape!(DrawContext2D{plane}(image, ax_1, ax_2, center), shape)
            return any(!iszero, image)
        end
        @test drawn(near, near)
        @test !drawn(far, near)
        @test !drawn(near, far)
    end
end

end
