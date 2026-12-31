using Test
using GeometricMedicalPhantoms
using Statistics

if !isdefined(Main, :utils_included)
    include("utils.jl")
end

@testset "generate_cardiac_signals" begin
    # Test basic parameters: duration and fs
    @testset "Time vector length and sampling" begin
        duration = 10.0
        fs = 500.0
        hr = 70.0

        t, vols = generate_cardiac_signals(duration, fs; heart_rate = hr)

        expected_length = Int(duration * fs)
        @test length(t) == expected_length
        @test length(vols.lv) == expected_length
        @test length(vols.rv) == expected_length
        @test length(vols.la) == expected_length
        @test length(vols.ra) == expected_length
        @test length(keys(vols)) == 4

        # Check time vector starts at 0 and has correct spacing
        @test t[1] ≈ 0.0
        @test t[end] ≈ duration - 1 / fs
        @test all(diff(t) .≈ 1 / fs)
    end

    # Test heart rate (hr)
    @testset "Heart rate" begin
        duration = 60.0  # 1 minute
        fs = 500.0
        hr = 60.0  # 60 beats per minute

        t, vols = generate_cardiac_signals(duration, fs; heart_rate = hr)

        # Count number of peaks in LV (ventricle should have clear systole/diastole cycles)
        num_peaks = count_peaks(vols.lv)

        # Allow some tolerance due to modulation
        # Should be approximately hr beats in 1 minute
        @test num_peaks >= hr - 5
        @test num_peaks <= hr + 5
    end

    @testset "Heart rate variability" begin
        # Without the modulation of the systole, the volume is smallest at the same phase of every beat.
        beats(hr_var_amp, hr_var_freq) = begin
            physiology = CardiacPhysiology(; hr_var_amp, hr_var_freq, s_frac_mod_amp = 0.0)
            t, vols = generate_cardiac_signals(40.0, 1000.0; heart_rate = 60.0, physiology)
            lowest = [i for i in 2:(length(t) - 1) if vols.lv[i - 1] > vols.lv[i] <= vols.lv[i + 1]]
            return diff(t[lowest])
        end
        for amplitude in (0.03, 0.1)
            shortest, longest = extrema(beats(amplitude, 0.05))
            @test shortest ≈ 1 / (1 + amplitude) atol = 0.003
            @test longest ≈ 1 / (1 - amplitude) atol = 0.003
        end
        @test beats(0.0, 0.1) ≈ ones(39) atol = 0.002
        @test beats(0.03, 0.0) ≈ ones(39) atol = 0.002
    end

    # Test volume ranges from CardiacPhysiology
    @testset "Volume ranges from CardiacPhysiology" begin
        duration = 10.0
        fs = 500.0
        hr = 70.0

        # Test with default physiology
        phys_default = CardiacPhysiology()
        t, vols = generate_cardiac_signals(duration, fs; heart_rate = hr, physiology = phys_default)

        # Left ventricle should range between ESV and EDV
        @test minimum(vols.lv) >= phys_default.lv_esv - 10  # tolerance for baseline wander
        @test maximum(vols.lv) <= phys_default.lv_edv + 10

        # Right ventricle should range between ESV and EDV
        @test minimum(vols.rv) >= phys_default.rv_esv - 10
        @test maximum(vols.rv) <= phys_default.rv_edv + 10

        # Left atrium should range between min and max
        @test minimum(vols.la) >= phys_default.la_min - 10
        @test maximum(vols.la) <= phys_default.la_max + 10

        # Right atrium should range between min and max
        @test minimum(vols.ra) >= phys_default.ra_min - 10
        @test maximum(vols.ra) <= phys_default.ra_max + 10

        # Test with custom physiology
        phys_custom = CardiacPhysiology(
            lv_edv = 150.0, lv_esv = 60.0,
            rv_edv = 160.0, rv_esv = 70.0,
            la_min = 25.0, la_max = 70.0,
            ra_min = 25.0, ra_max = 70.0
        )
        t2, vols2 = generate_cardiac_signals(duration, fs; heart_rate = hr, physiology = phys_custom)

        @test minimum(vols2.lv) >= phys_custom.lv_esv - 10
        @test maximum(vols2.lv) <= phys_custom.lv_edv + 10
        @test minimum(vols2.rv) >= phys_custom.rv_esv - 10
        @test maximum(vols2.rv) <= phys_custom.rv_edv + 10

        # Verify custom range produces different volumes
        @test !isapprox(maximum(vols2.lv), maximum(vols.lv), atol = 5.0)
    end

    # Test different heart rates
    @testset "Different heart rates" begin
        duration = 30.0
        fs = 500.0

        # Test slow heart rate
        hr_slow = 50.0
        t_slow, vols_slow = generate_cardiac_signals(duration, fs; heart_rate = hr_slow)

        # Test fast heart rate
        hr_fast = 100.0
        t_fast, vols_fast = generate_cardiac_signals(duration, fs; heart_rate = hr_fast)

        # Both should have same length based on duration and fs
        @test length(vols_slow.lv) == length(vols_fast.lv)

        # Fast heart rate should have more cycles (more zero-crossings)
        crossings_slow = count_zero_crossings(vols_slow.lv)
        crossings_fast = count_zero_crossings(vols_fast.lv)
        @test crossings_fast == crossings_slow * 2
    end

    # Test signal properties
    @testset "Signal properties" begin
        duration = 10.0
        fs = 500.0
        hr = 70.0

        t, vols = generate_cardiac_signals(duration, fs; heart_rate = hr)

        # All signals should be continuous (no NaN or Inf)
        @test all(isfinite.(vols.lv))
        @test all(isfinite.(vols.rv))
        @test all(isfinite.(vols.la))
        @test all(isfinite.(vols.ra))

        # All signals should vary (not constant)
        std_lv = std(vols.lv)
        @test std_lv > 0.0

        std_rv = std(vols.rv)
        @test std_rv > 0.0

        # Signals should be smooth (no abrupt jumps)
        @test maximum(abs.(diff(vols.lv))) < 10.0  # No jump larger than 10mL per sample
        @test maximum(abs.(diff(vols.rv))) < 10.0
        @test maximum(abs.(diff(vols.la))) < 10.0
        @test maximum(abs.(diff(vols.ra))) < 10.0
    end

    # Test physiological relationship: ventricles vs atria
    @testset "Ventricle-atrium phase relationship" begin
        duration = 10.0
        fs = 500.0
        hr = 70.0

        t, vols = generate_cardiac_signals(duration, fs; heart_rate = hr)

        # Ventricles and atria should be roughly in opposite phase
        # When ventricles are filling (diastole, high volume),
        # atria are emptying (low volume), and vice versa

        # Calculate correlation - should be negative or weakly positive
        mean_lv = mean(vols.lv)
        mean_la = mean(vols.la)

        centered_lv = vols.lv .- mean_lv
        centered_la = vols.la .- mean_la

        covariance = sum(centered_lv .* centered_la) / length(vols.lv)
        std_lv = sqrt(sum(centered_lv .^ 2) / length(vols.lv))
        std_la = sqrt(sum(centered_la .^ 2) / length(vols.la))
        correlation = covariance / (std_lv * std_la)

        # Correlation should not be strongly positive (they're out of phase)
        @test correlation < 0.5
    end

    # Test default arguments
    @testset "Default arguments" begin
        # Should work with all defaults
        t, vols = generate_cardiac_signals()
        @test t == generate_respiratory_signal()[1]
        @test all(isfinite.(vols.lv))
        @test all(isfinite.(vols.rv))
        @test all(isfinite.(vols.la))
        @test all(isfinite.(vols.ra))
    end

    # With 60 beats per minute and a constant heart rate, the phase of the beat is the fractional part of the time.
    steady(; kwargs...) = CardiacPhysiology(; hr_var_amp = 0.0, s_frac_mod_amp = 0.0, a_amp_amp = 0.0, kwargs...)
    beat(physiology, duration = 1.0) = generate_cardiac_signals(duration, 1000.0; heart_rate = 60.0, physiology)
    at_phase(volumes, phase) = map(v -> v[round(Int, 1000 * phase) + 1], volumes)

    @testset "Shape of the curves" begin
        physiology = steady(
            s_frac_base = 0.5, lv_edv = 150.0, lv_esv = 50.0, rv_edv = 170.0, rv_esv = 70.0,
            la_min = 20.0, la_max = 60.0, ra_min = 30.0, ra_max = 80.0,
            ventricular_ejection_power = 3.0, lv_filling_power = 2.0, rv_filling_power = 1.0,
            atrial_fill_power = 2.0, atrial_emptying_power = 3.0,
        )
        _, volumes = beat(physiology)
        @test collect(at_phase(volumes, 0.0)) ≈ [150, 170, 20, 30]
        # In the middle of the systole, 1/8 of the stroke volume is left, and 1/4 of the atrial filling is done.
        @test collect(at_phase(volumes, 0.25)) ≈ [50 + 100 / 8, 70 + 100 / 8, 20 + 40 / 4, 30 + 50 / 4]
        @test collect(at_phase(volumes, 0.5)) ≈ [50, 70, 60, 80]
        # In the middle of the diastole, the ventricles are filled to 1/4 and 1/2, and 1/8 is left in the atria.
        @test collect(at_phase(volumes, 0.75)) ≈ [50 + 100 / 4, 70 + 100 / 2, 20 + 40 / 8, 30 + 50 / 8]
    end

    @testset "Atrial kick and contraction" begin
        fractions = (lv_kick_amp_frac = 0.1, rv_kick_amp_frac = 0.2, la_contr_amp_frac = 0.3, ra_contr_amp_frac = 0.4)
        centers = (lv_kick_center = 0.8, rv_kick_center = 0.8, la_contr_center = 0.8, ra_contr_center = 0.8)
        none = map(zero, fractions)
        _, volumes = beat(steady(; s_frac_base = 0.5, centers..., fractions...))
        _, smooth = beat(steady(; s_frac_base = 0.5, centers..., none...))
        # The ranges of the volumes are 75, 75, 30 and 30 mL. The phase 0.9 is at 80 % of the diastole.
        @test collect(at_phase(volumes, 0.9)) .- collect(at_phase(smooth, 0.9)) ≈ [7.5, 15, -9, -12]
        @test collect(at_phase(volumes, 0.6)) ≈ collect(at_phase(smooth, 0.6))
    end

    @testset "Slow variations" begin
        t, plain = beat(steady(), 20.0)
        wave(frequency, phase = 0.0) = sin.(2π .* frequency .* t .+ phase)
        _, volumes = beat(steady(v_amp_amp = 0.1, v_amp_freq = 0.2), 20.0)
        @test volumes.lv ≈ plain.lv .* (1 .+ 0.1 .* wave(0.2))
        @test volumes.rv ≈ plain.rv .* (1 .+ 0.1 .* wave(0.2))
        @test volumes.la == plain.la && volumes.ra == plain.ra
        _, volumes = beat(steady(a_amp_amp = 0.1, a_amp_freq = 0.2, atrial_phase_shift = 1.0), 20.0)
        @test volumes.la ≈ plain.la .* (1 .+ 0.1 .* wave(0.2, 1.0))
        @test volumes.ra ≈ plain.ra .* (1 .+ 0.1 .* wave(0.2, 1.0))
        @test volumes.lv == plain.lv && volumes.rv == plain.rv
        _, volumes = beat(steady(bw_amp = 5.0, bw_freq = 0.2, atrial_bw_coupling = 0.4), 20.0)
        @test volumes.lv ≈ plain.lv .+ 5 .* wave(0.2)
        @test volumes.rv ≈ plain.rv .+ 5 .* wave(0.2)
        @test volumes.la ≈ plain.la .+ 2 .* wave(0.2)
        @test volumes.ra ≈ plain.ra .+ 2 .* wave(0.2)
    end

    @testset "Duration of the systole" begin
        physiology = CardiacPhysiology(hr_var_amp = 0.0, s_frac_mod_amp = 0.2, s_frac_mod_freq = 0.25)
        t, volumes = beat(physiology, 4.0)
        # The ventricles are empty at the end of the systole.
        for k in 0:3
            of_beat = (1000 * k + 1):(1000 * (k + 1))
            time_of_minimum = t[of_beat[argmin(volumes.lv[of_beat])]]
            expected = 0.35 * (1 + 0.2 * sin(2π * 0.25 * time_of_minimum))
            @test time_of_minimum - k ≈ expected atol = 0.003
        end
    end

    @testset "Named waveform-shaping parameters" begin
        duration = 10.0
        fs = 500.0
        hr = 70.0

        t_default, vols_default = generate_cardiac_signals(duration, fs; heart_rate = hr)
        phys_shaped = CardiacPhysiology(
            s_frac_mod_amp = 0.0,
            lv_filling_power = 1.4,
            rv_filling_power = 1.3,
            atrial_fill_power = 1.1,
            atrial_emptying_power = 2.2,
            atrial_phase_shift = 0.0,
            atrial_bw_coupling = 0.3,
        )
        t_shaped, vols_shaped = generate_cardiac_signals(duration, fs; heart_rate = hr, physiology = phys_shaped)

        @test t_default == t_shaped
        @test !isapprox(std(vols_default.lv), std(vols_shaped.lv), rtol = 1.0e-3)
        @test !isapprox(std(vols_default.la), std(vols_shaped.la), rtol = 1.0e-3)
    end
end
