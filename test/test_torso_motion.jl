module TestTorsoMotion

using GeometricMedicalPhantoms
using Test

const GMP = GeometricMedicalPhantoms
const IDS = TorsoIntensities((1.0:11.0)...)

# Collects the shapes instead of drawing them.
struct ShapeList
    shapes::Vector{Any}
end
GMP.draw_shape!(list::ShapeList, shape::GMP.Shape) = (push!(list.shapes, shape); nothing)

# Shapes of a part of the torso at a lung volume in liters
function shapes_of(part, lung_volume)
    list = ShapeList([])
    scales = GMP.cardiac_scales((1.0, 1.0, 1.0, 1.0))
    GMP.draw_torso_shapes!(list, lung_volume, scales, IDS)
    return filter(s -> s.intensity.value == getfield(IDS, part), list.shapes)
end

# Differences of a coordinate of all shapes of a part between expiration and inspiration
change(part, coordinate) =
    [getfield(b, coordinate) - getfield(a, coordinate) for (a, b) in zip(shapes_of(part, 2.0), shapes_of(part, 5.0))]

@testset "Motion of the torso" begin
    @testset "Forward motion" begin
        chest = first(change(:vessels_blood, :cy))
        @test chest < -0.01
        @test all(≈(chest), change(:vessels_blood, :cy))
        # The organs next to the diaphragm move less than the chest wall.
        for part in (:heart, :lv_blood, :rv_blood, :la_blood, :ra_blood, :liver, :stomach)
            @test all(≈(0.8 * chest), change(part, :cy))
        end
    end

    @testset "Abdominal organs" begin
        descent = first(change(:liver, :cz))
        @test descent < -0.01
        for part in (:liver, :stomach)
            @test all(≈(descent), change(part, :cz))
            # The width and the depth grow by 4 % from 1.2 to 6 L, and the height is constant.
            for (small, large) in zip(shapes_of(part, 1.2), shapes_of(part, 6.0))
                @test large.rx / small.rx ≈ large.ry / small.ry ≈ 1.04
                @test large.rz == small.rz
            end
        end
    end

    @testset "Myocardium volume" begin
        # Filling a single chamber does not change the volume of the visible myocardium much.
        fov = (20, 20, 20)
        reference = (lv = 77.4, rv = 88.5, la = 39.3, ra = 39.4)
        mask = TorsoMask(heart = true)
        for (chamber, volumes) in (:lv => (60.0, 130.0), :rv => (65.0, 140.0), :la => (25.0, 70.0), :ra => (25.0, 70.0))
            signals = map(v -> [v, v], reference)
            phantom = create_torso_phantom(
                96, 96, 96; fov, intensities = mask, cardiac_volumes = merge(signals, NamedTuple{(chamber,)}((collect(volumes),)))
            )
            empty, full = count(phantom[:, :, :, 1]), count(phantom[:, :, :, 2])
            @test full ≈ empty rtol = 0.03
        end
    end
end

end
