module TestSlices

using GeometricMedicalPhantoms
using GeometricMedicalPhantoms: DrawContext2D, DrawContext3D, draw_shape!
using Test

@testset "Slices of the shapes match the volume" begin
    x, y, z = range(-1, 1, 21), range(-0.9, 1, 24), range(-1, 0.8, 27)
    shapes = (
        Ellipsoid(0.1, -0.15, 0.05, 0.4, 0.6, 0.8, 1.0),
        SuperEllipsoid(0.1, -0.15, 0.05, 0.4, 0.6, 0.8, (1.2, 2.5, 6.0), 1.0),
        RotatedEllipsoid(0.1, -0.15, 0.05, 0.4, 0.6, 0.8, 0.3, 0.5, 0.7, 1.0),
        CylinderX(0.1, -0.15, 0.05, 0.4, 1.1, 1.0),
        CylinderY(0.1, -0.15, 0.05, 0.4, 1.1, 1.0),
        CylinderZ(0.1, -0.15, 0.05, 0.4, 1.1, 1.0),
    )
    @testset "$(nameof(typeof(shape)))" for shape in shapes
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

end
