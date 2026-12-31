module TestKomaExtension

using GeometricMedicalPhantoms
using Test

const WATER = TissueProperties(ρ = 1.0, T1 = 3.0, T2 = 2.0, T2s = 1.0)
const EMPTY = TissueProperties(ρ = 0.0, T1 = 1.0, T2 = 1.0)
const FAT = TissueProperties(ρ = 0.9, T1 = 0.3, T2 = 0.07, shift_ppm = -3.5)
torso_props(; kwargs...) =
    TorsoTissueProperties(; (name => WATER for name in fieldnames(TorsoTissueProperties))..., kwargs...)

@testset "KomaMRI extension" begin
    tubes = tubes_spins(24, 24, 8; n_tubes = 2)
    if isnothing(Base.get_extension(GeometricMedicalPhantoms, :GeometricMedicalPhantomsKomaMRIBaseExt))
        @test_throws "using KomaMRI" koma_phantom(tubes, TubesTissueProperties(outer_cylinder = WATER, tube_wall = EMPTY, tube_fillings = [FAT, WATER]))
    end

    @eval using KomaMRIBase: KomaMRIBase, MotionList, NoMotion, get_spin_coords

    @testset "Static phantom" begin
        props = TubesTissueProperties(outer_cylinder = WATER, tube_wall = EMPTY, tube_fillings = [FAT, WATER])
        @test_throws "B0" koma_phantom(tubes, props)
        obj = koma_phantom(tubes, props; B0 = 1.5, name = "tubes")
        @test obj isa KomaMRIBase.Phantom{Float32}
        @test obj.name == "tubes"
        @test obj.motion isa NoMotion
        keep = findall(!=(2), tubes.tissue)
        @test obj.x == tubes.x[keep] && obj.y == tubes.y[keep] && obj.z == tubes.z[keep]
        fat = tubes.tissue[keep] .== 3
        @test all(==(0.9f0), obj.ρ[fat]) && all(==(1.0f0), obj.ρ[.!fat])
        @test all(==(0.3f0), obj.T1[fat]) && all(==(2.0f0), obj.T2[.!fat]) && all(==(1.0f0), obj.T2s[.!fat])
        # -3.5 ppm of the proton frequency at 1.5 T (63.87 MHz)
        @test all(≈(-2π * 223.5; rtol = 1.0e-3), obj.Δw[fat])
        @test all(iszero, obj.Δw[.!fat])
    end

    @testset "Mismatched tissues" begin
        @test_throws "do not match" koma_phantom(tubes, torso_props())
        @test_throws "do not match" koma_phantom(tubes, TubesTissueProperties(outer_cylinder = WATER, tube_wall = WATER, tube_fillings = [WATER]))
        @test_throws "no spins" koma_phantom(tubes, TubesTissueProperties(outer_cylinder = EMPTY, tube_wall = EMPTY, tube_fillings = [EMPTY, EMPTY]))
    end

    @testset "Moving torso" begin
        t, resp = generate_respiratory_signal(4.0, 25.0; respiratory_rate = 15.0)
        _, volumes = generate_cardiac_signals(4.0, 25.0; heart_rate = 70.0)
        spins = torso_spins(24, 24, 24; respiratory_signal = resp, cardiac_volumes = volumes, time = t, eltype = Float64)
        obj = koma_phantom(spins, torso_props(lung = EMPTY))
        @test obj.motion isa MotionList
        @test length(spins.motion) == 10
        keep = findall(!=(1), spins.tissue)
        @test length(obj) == length(keep)
        @test all(iszero, obj.Δw)
        for m in (1, 40, 77)
            x, _, z = get_spin_coords(obj.motion, obj.x, obj.y, obj.z, [t[m];;])
            displacement(field) = sum(spins.motion) do motion
                u = getfield(motion, field)[keep, :]
                i = clamp(searchsortedlast(motion.t, t[m]), 1, length(motion.t) - 1)
                w = (t[m] - motion.t[i]) / (motion.t[i + 1] - motion.t[i])
                s = ((1 - w) * motion.t_unit[i] + w * motion.t_unit[i + 1]) * (size(u, 2) - 1)
                k = min(floor(Int, s), size(u, 2) - 2)
                (1 - (s - k)) .* u[:, k + 1] .+ (s - k) .* u[:, k + 2]
            end
            @test vec(x) ≈ spins.x[keep] .+ displacement(:dx)
            @test vec(z) ≈ spins.z[keep] .+ displacement(:dz)
        end
        breathing = torso_spins(16, 16, 16; respiratory_signal = resp, time = t)
        @test koma_phantom(breathing, torso_props()).motion isa KomaMRIBase.Motion
    end
end

end
