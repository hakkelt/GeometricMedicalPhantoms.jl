"""
    CardiacPhysiology(; lv_edv=130.0, lv_esv=55.0, ...)

Parameters of the simulated heartbeat, for the keyword `physiology` of [`generate_cardiac_signals`](@ref). Volumes are in
mL and must be positive, with the minimum not above the maximum. The torso phantom accepts 30 to 250 mL for the ventricles
and 10 to 100 mL for the atria.

# Fields

Volumes:
- `lv_edv`, `lv_esv`: End-diastolic and end-systolic volume of the left ventricle (default: 130 and 55)
- `rv_edv`, `rv_esv`: The same for the right ventricle (default: 140 and 65)
- `la_min`, `la_max`: Volumes of the left atrium between which it fills and empties (default: 30 and 60). The atrial
  contraction reduces the volume below `la_min`, to about 25 mL with the default values.
- `ra_min`, `ra_max`: The same for the right atrium (default: 30 and 60)

Slow variations, with amplitudes as fractions unless noted and frequencies in Hz:
- `hr_var_amp`, `hr_var_freq`: Heart rate (default: 0.03 and 0.1)
- `v_amp_amp`, `v_amp_freq`: Volumes of the ventricles (default: 0, so off, and 0.08)
- `a_amp_amp`, `a_amp_freq`: Volumes of the atria (default: 0.02 and 0.09)
- `atrial_phase_shift`: Phase of the variation of the atria in radians (default: 0.7)
- `bw_amp`, `bw_freq`: Baseline wander, with the amplitude in mL (default: 0, so off, and 0.03)
- `atrial_bw_coupling`: Fraction of the baseline wander that is added to the atria (default: 0.8)
- `s_frac_mod_amp`, `s_frac_mod_freq`: Systole fraction (default: 0.08 and 0.1)

Shape of the curves:
- `s_frac_base`: Systole as a fraction of the cardiac cycle, between 0 and 1 (default: 0.35)
- `ventricular_ejection_power`: Exponent of the ejection curve (default: 3)
- `lv_filling_power`, `rv_filling_power`: Exponents of the filling curves of the ventricles (default: 2.2 and 2)
- `atrial_fill_power`, `atrial_emptying_power`: Exponents of the filling and emptying curves of the atria (default: 1.5
  and 3)

Atrial contraction at the end of the diastole. The amplitudes are fractions of the difference between the largest and
smallest volume of the chamber, and the centers and widths are fractions of the diastole:
- `lv_kick_amp_frac`, `lv_kick_center`, `lv_kick_width`: Additional filling of the left ventricle (default: 0.07, 0.92
  and 0.04)
- `rv_kick_amp_frac`, `rv_kick_center`, `rv_kick_width`: Additional filling of the right ventricle (default: 0.06, 0.92
  and 0.05)
- `la_contr_amp_frac`, `la_contr_center`, `la_contr_width`: Additional emptying of the left atrium (default: 0.15, 0.95
  and 0.03)
- `ra_contr_amp_frac`, `ra_contr_center`, `ra_contr_width`: Additional emptying of the right atrium (default: 0.12, 0.95
  and 0.03)

# Example
```julia
regular = CardiacPhysiology(lv_edv = 160.0, lv_esv = 90.0, hr_var_amp = 0.0)
t, volumes = generate_cardiac_signals(10.0, 50.0; heart_rate = 60, physiology = regular)
```
"""
Base.@kwdef struct CardiacPhysiology
    lv_edv::Float64 = 130.0
    lv_esv::Float64 = 55.0
    rv_edv::Float64 = 140.0
    rv_esv::Float64 = 65.0
    la_min::Float64 = 30.0
    la_max::Float64 = 60.0
    ra_min::Float64 = 30.0
    ra_max::Float64 = 60.0
    # Modulation and wander parameters
    hr_var_amp::Float64 = 0.03
    hr_var_freq::Float64 = 0.1
    v_amp_amp::Float64 = 0.0
    v_amp_freq::Float64 = 0.08
    a_amp_amp::Float64 = 0.02
    a_amp_freq::Float64 = 0.09
    bw_amp::Float64 = 0.0
    bw_freq::Float64 = 0.03
    s_frac_base::Float64 = 0.35
    s_frac_mod_amp::Float64 = 0.08
    s_frac_mod_freq::Float64 = 0.1
    ventricular_ejection_power::Float64 = 3.0
    lv_filling_power::Float64 = 2.2
    rv_filling_power::Float64 = 2.0
    atrial_fill_power::Float64 = 1.5
    atrial_emptying_power::Float64 = 3.0
    atrial_phase_shift::Float64 = 0.7
    atrial_bw_coupling::Float64 = 0.8
    # Ventricular atrial kick parameters (fractions relative to stroke/amplitude)
    lv_kick_amp_frac::Float64 = 0.07
    lv_kick_center::Float64 = 0.92
    lv_kick_width::Float64 = 0.04
    rv_kick_amp_frac::Float64 = 0.06
    rv_kick_center::Float64 = 0.92
    rv_kick_width::Float64 = 0.05
    # Atrial contraction parameters
    la_contr_amp_frac::Float64 = 0.15
    la_contr_center::Float64 = 0.95
    la_contr_width::Float64 = 0.03
    ra_contr_amp_frac::Float64 = 0.12
    ra_contr_center::Float64 = 0.95
    ra_contr_width::Float64 = 0.03
    CardiacPhysiology(args...) = check_parameters(new(args...))
end

function check_parameters(p::CardiacPhysiology)
    ranges = ((p.lv_esv, p.lv_edv), (p.rv_esv, p.rv_edv), (p.la_min, p.la_max), (p.ra_min, p.ra_max))
    all(((low, high),) -> 0 < low <= high < Inf, ranges) || throw(
        ArgumentError("the chamber volumes must be positive, and the smallest volume must not exceed the largest")
    )
    0 < p.s_frac_base < 1 || throw(ArgumentError("s_frac_base must be between 0 and 1"))
    return p
end

"""
    generate_cardiac_signals(duration=10.0, fs=50.0; heart_rate=70.0, physiology=CardiacPhysiology()) -> (t, volumes)

Simulate the blood volumes of the four heart chambers.

# Arguments
- `duration::Real`: Duration of the signals in seconds
- `fs::Real`: Sampling frequency in Hz

# Keywords
- `heart_rate::Real`: Beats per minute
- `physiology::CardiacPhysiology`: Volumes, variability and shape of the curves, see [`CardiacPhysiology`](@ref)

# Returns
- `t`: Vector of the time points in seconds, from 0 to `duration - 1/fs`
- `volumes`: Named tuple of vectors with the volumes in mL: `lv` and `rv` for the left and right ventricle, `la` and `ra`
  for the left and right atrium. [`create_torso_phantom`](@ref) and [`torso_spins`](@ref) accept it as `cardiac_volumes`.

# Description
The signals start at the end of the diastole. The ventricles contract during the systole while the atria fill, and the
opposite happens during the diastole. By default the heart rate, the length of the systole and the volumes of the atria
vary slowly. `physiology` can also turn on a variation of the ventricles and a baseline wander.

An `ArgumentError` is thrown if `duration`, `fs` or `heart_rate` is not positive, or if `duration` is shorter than one
sample.

# Example
```jldoctest
julia> using GeometricMedicalPhantoms

julia> t, volumes = generate_cardiac_signals(10.0, 50.0; heart_rate = 60.0);

julia> keys(volumes), length(volumes.lv)
((:lv, :rv, :la, :ra), 500)
```
"""
function generate_cardiac_signals(
        duration = 10.0, fs = 50.0;
        heart_rate::Real = 70.0, physiology::CardiacPhysiology = CardiacPhysiology()
    )
    t = collect(signal_times(duration, fs))
    check_positive(heart_rate, "heart_rate")

    # Heart rate in Hz and cycle period
    hr_hz = heart_rate / 60.0
    T = 1.0 / hr_hz
    # Slight variation in heart rate over time
    t_var = modulated_time(t, physiology.hr_var_amp, physiology.hr_var_freq)
    # Phase in [0,1) for each sample
    ϕ = mod.(t_var, T) ./ T

    # Systole fraction (approximate)
    s_frac_base = physiology.s_frac_base
    s_frac_t = s_frac_base .* (1 .+ physiology.s_frac_mod_amp .* sin.(2π .* physiology.s_frac_mod_freq .* t))
    mask_s = ϕ .< s_frac_t
    x_s = clamp.(ϕ ./ s_frac_t, 0.0, 1.0)
    x_d = clamp.((ϕ .- s_frac_t) ./ (1 .- s_frac_t), 0.0, 1.0)

    # Ventricles: fast ejection, slower filling with atrial kick
    lv = zeros(length(t))
    rv = zeros(length(t))

    lv_range = physiology.lv_edv - physiology.lv_esv
    rv_range = physiology.rv_edv - physiology.rv_esv

    lv_s = physiology.lv_edv .- lv_range .* (1 .- (1 .- x_s) .^ physiology.ventricular_ejection_power)
    rv_s = physiology.rv_edv .- rv_range .* (1 .- (1 .- x_s) .^ physiology.ventricular_ejection_power)

    lv_d_base = physiology.lv_esv .+ lv_range .* (x_d .^ physiology.lv_filling_power)
    rv_d_base = physiology.rv_esv .+ rv_range .* (x_d .^ physiology.rv_filling_power)
    lv_kick = physiology.lv_kick_amp_frac .* lv_range .* exp.(-((x_d .- physiology.lv_kick_center) ./ physiology.lv_kick_width) .^ 2)
    rv_kick = physiology.rv_kick_amp_frac .* rv_range .* exp.(-((x_d .- physiology.rv_kick_center) ./ physiology.rv_kick_width) .^ 2)

    lv_d = lv_d_base .+ lv_kick
    rv_d = rv_d_base .+ rv_kick

    lv[mask_s] .= lv_s[mask_s]
    lv[.!mask_s] .= lv_d[.!mask_s]

    rv[mask_s] .= rv_s[mask_s]
    rv[.!mask_s] .= rv_d[.!mask_s]

    # Atria: fill during ventricular systole, empty during diastole with atrial contraction
    la = zeros(length(t))
    ra = zeros(length(t))

    la_range = physiology.la_max - physiology.la_min
    ra_range = physiology.ra_max - physiology.ra_min

    la_s = physiology.la_min .+ la_range .* (x_s .^ physiology.atrial_fill_power)
    ra_s = physiology.ra_min .+ ra_range .* (x_s .^ physiology.atrial_fill_power)

    la_d_base = physiology.la_max .- la_range .* (1 .- (1 .- x_d) .^ physiology.atrial_emptying_power)
    ra_d_base = physiology.ra_max .- ra_range .* (1 .- (1 .- x_d) .^ physiology.atrial_emptying_power)
    la_contr = physiology.la_contr_amp_frac .* la_range .* exp.(-((x_d .- physiology.la_contr_center) ./ physiology.la_contr_width) .^ 2)
    ra_contr = physiology.ra_contr_amp_frac .* ra_range .* exp.(-((x_d .- physiology.ra_contr_center) ./ physiology.ra_contr_width) .^ 2)

    la_d = la_d_base .- la_contr
    ra_d = ra_d_base .- ra_contr

    la[mask_s] .= la_s[mask_s]
    la[.!mask_s] .= la_d[.!mask_s]

    ra[mask_s] .= ra_s[mask_s]
    ra[.!mask_s] .= ra_d[.!mask_s]

    # Slow amplitude modulation and baseline wander
    v_amp = 1 .+ physiology.v_amp_amp .* sin.(2π .* physiology.v_amp_freq .* t)
    a_amp = 1 .+ physiology.a_amp_amp .* sin.(2π .* physiology.a_amp_freq .* t .+ physiology.atrial_phase_shift)
    bw = physiology.bw_amp .* sin.(2π .* physiology.bw_freq .* t)
    lv .= lv .* v_amp .+ bw
    rv .= rv .* v_amp .+ bw
    la .= la .* a_amp .+ physiology.atrial_bw_coupling .* bw
    ra .= ra .* a_amp .+ physiology.atrial_bw_coupling .* bw

    return t, (lv = lv, rv = rv, la = la, ra = ra)
end
