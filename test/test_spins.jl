module TestSpins

using GeometricMedicalPhantoms
using Statistics: mean
using Test

const GMP = GeometricMedicalPhantoms

voxel_axis(n, fov) = (collect(1:n) .- (n + 1) / 2) .* (fov / n)

# Tissue index of every voxel according to the spins
function tissue_map(spins, dims, fov)
    labels = zeros(Int, dims)
    for n in 1:length(spins)
        p = 100 .* (spins.x[n], spins.y[n], spins.z[n])
        labels[(floor.(Int, (p ./ fov .+ 0.5) .* dims) .+ 1)...] = spins.tissue[n]
    end
    return labels
end

interpolate(t, v, q) = q <= t[1] ? v[1] : q >= t[end] ? v[end] :
    (k = searchsortedlast(t, q); v[k] + (q - t[k]) / (t[k + 1] - t[k]) * (v[k + 1] - v[k]))

# Spin positions in meters at time `q`
function positions(spins, q)
    p = Float64[spins.x spins.y spins.z]
    for m in spins.motion
        s = interpolate(m.t, m.t_unit, q) * (size(m.dx, 2) - 1)
        k = clamp(floor(Int, s), 0, size(m.dx, 2) - 2)
        w = s - k
        for (d, u) in enumerate((m.dx, m.dy, m.dz))
            p[:, d] .+= (1 - w) .* u[:, k + 1] .+ w .* u[:, k + 2]
        end
    end
    return p
end

# Analytic tissue at a point in normalized coordinates
struct ShapeList
    shapes::Vector{Any}
end
GMP.draw_shape!(ctx::ShapeList, shape::GMP.Shape) = (push!(ctx.shapes, shape); nothing)
exponents(::Ellipsoid) = (2.0, 2.0, 2.0)
exponents(s::SuperEllipsoid) = s.ex
function tissue_at(shapes, p)
    k = findlast(shapes) do s
        sum(abs.((p[1] - s.cx, p[2] - s.cy, p[3] - s.cz) ./ (s.rx, s.ry, s.rz)) .^ exponents(s)) <= 1
    end
    return isnothing(k) ? 0 : Int(shapes[k].intensity.value)
end

const TORSO_IDS = TorsoIntensities((1.0:11.0)...)

@testset "Spin phantoms" begin
    @testset "Tissue properties" begin
        p = TissueProperties(ρ = 1, T1 = 1.0, T2 = 0.1)
        @test p.T2s == 0.1 && p.shift_ppm == 0
        @test_throws "T1 must be positive" TissueProperties(ρ = 1, T1 = 0, T2 = 0.1)
        @test_throws "ρ must be finite" TissueProperties(ρ = -1, T1 = 1, T2 = 0.1)
        @test_throws "shift_ppm must be finite" TissueProperties(ρ = 1, T1 = 1, T2 = 0.1, shift_ppm = NaN)
        others = (name => p for name in fieldnames(TorsoTissueProperties) if name != :liver)
        @test_throws "liver" TorsoTissueProperties(; others...)
        @test fieldnames(TorsoTissueProperties) == fieldnames(TorsoIntensities)
        @test fieldnames(SheppLoganTissueProperties) == fieldnames(SheppLoganIntensities)
    end

    @testset "Static spins match the rendered phantoms" begin
        dims, fov = (40, 36, 32), (30.0, 28.0, 32.0)
        spins = torso_spins(dims...; fov)
        @test spins isa SpinPhantom{Float32}
        @test isempty(spins.motion)
        @test occursin("$(length(spins)) spins", repr(spins))
        @test tissue_map(spins, dims, fov) == create_torso_phantom(dims...; fov, intensities = TORSO_IDS)

        fov = (20.0, 20.0, 20.0)
        powers = SheppLoganIntensities((2.0 .^ (0:11))...)
        rendered = round.(Int, create_shepp_logan_phantom(dims...; fov, intensities = powers, eltype = Float64))
        topmost = map(v -> v == 0 ? 0 : ndigits(v; base = 2), rendered)
        spins = shepp_logan_spins(dims...; fov, eltype = Float64)
        @test spins isa SpinPhantom{Float64}
        @test tissue_map(spins, dims, fov) == topmost

        fov = (10.0, 10.0, 10.0)
        ids = TubesIntensities(outer_cylinder = 1.0, tube_wall = 2.0, tube_fillings = [3.0, 4.0, 5.0])
        rendered = create_tubes_phantom(dims...; fov, intensities = ids)
        spins = tubes_spins(dims...; fov, n_tubes = 3)
        @test spins.tissue_names == [:outer_cylinder, :tube_wall, :tube_filling_1, :tube_filling_2, :tube_filling_3]
        @test tissue_map(spins, dims, fov) == rendered
    end

    @testset "Slab selection" begin
        full = torso_spins(32, 32, 32)
        slab = torso_spins(32, 32, 4; fov = (30, 30, 30 * 4 / 32), center = (0, 0, 30 * 6 / 32))
        inside = findall(z -> 0.3 * 4 / 32 < z < 0.3 * 8 / 32, full.z)
        @test slab.tissue == full.tissue[inside]
        @test slab.x ≈ full.x[inside]
        @test slab.z ≈ full.z[inside]
        # The cylinder ends within one voxel of a slab that does not reach it
        @test length(tubes_spins(16, 16, 2; fov = (10, 10, 1), center = (0, 0, 4.3))) == 0
    end

    t, resp = generate_respiratory_signal(4.0, 25.0; respiratory_rate = 15.0)
    _, volumes = generate_cardiac_signals(4.0, 25.0; heart_rate = 70.0)
    n = 64

    @testset "Moving spins follow the rendered phantom" begin
        spins = torso_spins(n, n, n; respiratory_signal = resp, cardiac_volumes = volumes, time = t, blood_inflow = false)
        @test length(spins.motion) == 6
        @test all(m -> all(isfinite, m.dx) && all(isfinite, m.dy) && all(isfinite, m.dz), spins.motion)
        scales = GMP.precompute_cardiac_scales(volumes, length(t))
        sample = 1:23:length(spins)
        function agreement(p, m)
            ctx = ShapeList([])
            GMP.draw_torso_shapes!(ctx, GMP.lung_shape_volume(resp[m], scales[m]), scales[m], TORSO_IDS)
            return mean(i -> tissue_at(ctx.shapes, p[i, :] ./ 0.15) == spins.tissue[i], sample)
        end
        for m in (argmin(resp), argmax(resp), argmin(volumes.lv), argmax(volumes.lv))
            moved = agreement(positions(spins, t[m]), m)
            still = agreement(Float64[spins.x spins.y spins.z], m)
            @test moved > 0.98
            @test 1 - moved < 0.3 * (1 - still)
        end
        @test positions(spins, t[end] + 100) ≈ positions(spins, t[end])
    end

    @testset "Tissue around the heart is not compressed" begin
        fov, center = (18, 18, 18), (0.6, 0, 0.5)
        axes_cm = GMP.spin_axes((n, n, n), fov, center)
        spins = torso_spins(n, n, n; fov, center, cardiac_volumes = volumes, time = t, blood_inflow = false)
        # The spins start from the mid-range volume of the lung shapes
        volume = sum(extrema(s -> GMP.lung_shape_volume(2.7, s), GMP.precompute_cardiac_scales(volumes, length(t)))) / 2
        rest = GMP.mean_cardiac_scales(GMP.precompute_cardiac_scales(volumes, length(t)))
        owner, _ = GMP.shape_owners(ctx -> GMP.draw_torso_shapes!(ctx, volume, rest, TORSO_IDS), axes_cm, 15)
        background = findfirst(p -> all(p.radii .≈ GMP.HEART_BACKGROUND_RADII .* rest.background), GMP.torso_poses(volume, rest))
        shell = owner[findall(!iszero, owner)] .== background
        @test count(shell) > 1000
        for m in (argmax(volumes.lv), argmin(volumes.lv))
            p = 100 .* positions(spins, t[m]) .- [0.6 0 0.5]
            cells = [CartesianIndex((floor.(Int, (p[i, 1], p[i, 2], p[i, 3]) ./ 0.5625) .+ 20)...) for i in axes(p, 1)]
            counts = zeros(Int, 40, 40, 40)
            foreach(c -> counts[c] += 1, cells)
            # Mean spin density around the spins between the myocardium and the lungs, relative to the density at rest
            density = mean(counts[cells[shell]]) / 8
            @test 0.9 < density < 1.1
        end
    end

    @testset "Blood inflow" begin
        still = torso_spins(n, n, n; cardiac_volumes = volumes, time = t, blood_inflow = false)
        spins = torso_spins(n, n, n; cardiac_volumes = volumes, time = t)
        @test length(spins.motion) == 10
        @test all(m -> issorted(m.t; lt = <=) && extrema(m.t_unit) == (0, 1), spins.motion)
        scales = GMP.precompute_cardiac_scales(volumes, length(t))
        rest = GMP.mean_cardiac_scales(scales)
        for m in (argmin(volumes.lv), argmax(volumes.lv), argmin(volumes.la), length(t) ÷ 3)
            p = positions(spins, t[m])
            present = p[:, 1] .< 0.3
            # Spins per volume relative to the reference state
            for (id, scale) in zip(8:11, scales[m].cavity ./ rest.cavity)
                @test count(present .& (spins.tissue .== id)) / count(==(id), still.tissue) ≈ scale^3 rtol = 0.08
            end
            @test all(present[spins.tissue .< 8])
            ctx = ShapeList([])
            GMP.draw_torso_shapes!(ctx, GMP.lung_shape_volume(2.7, scales[m]), scales[m], TORSO_IDS)
            blood = findall(present .& (spins.tissue .>= 8))
            @test mean(i -> tissue_at(ctx.shapes, p[i, :] ./ 0.15) == spins.tissue[i], blood) > 0.95
        end
        # Late time points are far apart in single precision
        late = torso_spins(16, 16, 16; cardiac_volumes = volumes, time = t .+ 1000)
        @test all(m -> issorted(m.t; lt = <=), late.motion)
        constant = map(v -> fill(v[1], 3), volumes)
        @test isempty(torso_spins(16, 16, 16; cardiac_volumes = constant, time = 0:2).motion)
        # The spins of an enlarged heart
        large = (lv = [200.0, 150.0], rv = [200.0, 150.0], la = [60.0, 80.0], ra = [60.0, 80.0])
        spins = torso_spins(32, 32, 32; fov = (20, 20, 20), cardiac_volumes = large, time = [0, 1], blood_inflow = false, respiratory_states = 2)
        ids = create_torso_phantom(32, 32, 32; fov = (20, 20, 20), cardiac_volumes = map(v -> [sum(v) / 2], large), intensities = TORSO_IDS)
        @test count(==(8), spins.tissue) ≈ count(==(8), ids) rtol = 0.02
    end

    @testset "Jumps halfway between the time points" begin
        times, values = GMP.staircase(Float32[0, 1, 3, 4], [0.5, 0.5, 1.0, 0.5])
        @test times ≈ [0, 2, 2, 3.5, 3.5, 4] atol = 2.0e-5
        @test values == [0, 0, 1, 1, 0, 0]
    end

    @testset "Interpolation between voxels of different sizes" begin
        # x^2 + y^2 - 2z^2 solves the discrete Laplace equation exactly for every voxel size.
        dims, fov = (16, 14, 12), (16, 28, 36)
        axes_cm = GMP.spin_axes(dims, fov, (0, 0, 0))
        ball = Ellipsoid(0.0, 0.0, 0.0, 7.0, 12.0, 16.0, GMP.MaskingIntensityValue(1.0))
        owner, tissue = GMP.shape_owners(ctx -> GMP.draw_shape!(ctx, ball), axes_cm, 1)
        solver = GMP.DisplacementSolver(owner, tissue, axes_cm, fov, 1)
        exact = [p[1]^2 + p[2]^2 - 2 * p[3]^2 for _ in 1:3, p in solver.points]
        u = copy(exact)
        foreach(color -> u[:, color] .= 0, solver.free)
        @test maximum(abs, u .- exact) > 10
        changes = zeros(4)
        for _ in 1:500, color in solver.free
            GMP.relax_color!(u, solver, color, changes)
        end
        @test u ≈ exact
    end

    @testset "Independent motion components" begin
        breathing = torso_spins(32, 32, 32; respiratory_signal = resp, time = t, respiratory_states = 5)
        @test length(breathing.motion) == 1
        @test size(only(breathing.motion).dx) == (length(breathing), 5)
        @test extrema(only(breathing.motion).t_unit) == (0, 1)
        beating = torso_spins(32, 32, 32; cardiac_volumes = volumes, time = t, blood_inflow = false)
        @test length(beating.motion) == 6
        # The interpolated states agree with the exact solution between the states
        fine = torso_spins(32, 32, 32; respiratory_signal = resp, time = t, respiratory_states = 33)
        @test maximum(abs, positions(breathing, t[30]) .- positions(fine, t[30])) < 5.0e-5
        still = torso_spins(32, 32, 32; respiratory_signal = fill(2.5, 4), time = 0:3)
        @test isempty(still.motion)
    end

    @testset "Interfaces move with the shape on top" begin
        axes_cm = GMP.spin_axes((24, 20, 16), (24, 20, 16), (0, 0, 0))
        intensity(v) = GMP.MaskingIntensityValue(v)
        shapes(x, r) = (Ellipsoid(0.0, 0.0, 0.0, 9.0, 8.0, 7.0, intensity(1.0)), Ellipsoid(x, 0.0, 0.0, r, r, r, intensity(2.0)))
        draw(ss) = ctx -> foreach(s -> GMP.draw_shape!(ctx, s), ss)
        owner, tissue = GMP.shape_owners(draw(shapes(0.0, 3.0)), axes_cm, 1)
        solver = GMP.DisplacementSolver(owner, tissue, axes_cm, (24, 20, 16), 1)
        from = [GMP.ShapePose(s) for s in shapes(0.0, 3.0)]
        shifted = [GMP.ShapePose(s) for s in shapes(0.5, 3.0)]
        u = zeros(3, length(solver.points))
        GMP.solve_displacement!(u, solver, from, shifted; warm_start = false)
        inner = owner[findall(!iszero, owner)] .== 2
        @test all(≈(0.5; atol = 1.0e-2), u[1, inner])
        @test all(v -> -1.0e-2 <= v <= 0.51, u[1, :])
        @test maximum(abs, u[2:3, :]) < 1.0e-2
        free = falses(length(inner))
        foreach(color -> free[color] .= true, solver.free)
        @test any(v -> 0.1 < v < 0.4, u[1, free .& .!inner])
        @test_logs (:warn, r"did not converge") GMP.solve_displacement!(u, solver, from, shifted; warm_start = false, max_sweeps = 1)
    end

    @testset "Argument checks" begin
        @test_throws "is required for signals" torso_spins(8, 8, 8; respiratory_signal = resp)
        @test_throws "as many elements" torso_spins(8, 8, 8; respiratory_signal = resp, time = t[2:end])
        @test_throws "strictly increasing" torso_spins(8, 8, 8; respiratory_signal = [2.0, 3.0], time = [1.0, 1.0])
        @test_throws "cardiac volumes must be between" torso_spins(8, 8, 8; cardiac_volumes = map(v -> [1.0, 0.0], volumes), time = [0, 1])
        @test_throws "respiratory_states" torso_spins(8, 8, 8; respiratory_states = 1)
        @test_throws "are empty" torso_spins(8, 8, 8; respiratory_signal = Float64[], time = Float64[])
        @test_throws "respiratory signal must be" torso_spins(8, 8, 8; respiratory_signal = [2.0, NaN], time = [0, 1])
        @test_throws "positive integers" shepp_logan_spins(0, 8, 8)
        @test_throws "fov" shepp_logan_spins(8, 8, 8; fov = (20, 20))
        @test_throws "center" shepp_logan_spins(8, 8, 8; center = (0, 0))
        @test_throws "n_tubes" tubes_spins(8, 8, 8; n_tubes = 0)
    end
end

end
