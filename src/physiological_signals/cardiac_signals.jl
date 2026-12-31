"""
    CardiacPhysiology

Physiology constants controlling simulated cardiac chamber volumes (mL) and slow modulations.

Fields
- `lv_edv`: Left ventricle end-diastolic volume (mL)
- `lv_esv`: Left ventricle end-systolic volume (mL)
- `rv_edv`: Right ventricle end-diastolic volume (mL)
- `rv_esv`: Right ventricle end-systolic volume (mL)
- `la_min`, `la_max`: Left atrium min/max volumes (mL)
- `ra_min`, `ra_max`: Right atrium min/max volumes (mL)
- `hr_var_amp`, `hr_var_freq`: Heart rate variability amplitude (fraction) and frequency (Hz)
- `v_amp_amp`, `v_amp_freq`: Ventricular amplitude modulation amplitude (fraction) and frequency (Hz)
- `a_amp_amp`, `a_amp_freq`: Atrial amplitude modulation amplitude (fraction) and frequency (Hz)
- `bw_amp`, `bw_freq`: Baseline wander amplitude (mL) and frequency (Hz)
- `s_frac_base`: Base systole fraction (0..1)
- `s_frac_mod_amp`, `s_frac_mod_freq`: Slow systole-fraction modulation amplitude (fraction) and frequency (Hz)
- `ventricular_ejection_power`: Shape exponent for ventricular ejection during systole
- `lv_filling_power`, `rv_filling_power`: Shape exponents for ventricular filling during diastole
- `atrial_fill_power`, `atrial_emptying_power`: Shape exponents for atrial filling and emptying
- `atrial_phase_shift`: Phase offset (rad) used for atrial amplitude modulation
- `atrial_bw_coupling`: Fraction of baseline wander coupled into atrial volumes
- `lv_kick_amp_frac`, `lv_kick_center`, `lv_kick_width`: Left ventricle atrial kick amplitude fraction, center, and width
- `rv_kick_amp_frac`, `rv_kick_center`, `rv_kick_width`: Right ventricle atrial kick amplitude fraction, center, and width
- `la_contr_amp_frac`, `la_contr_center`, `la_contr_width`: Left atrium contraction amplitude fraction, center, and width
- `ra_contr_amp_frac`, `ra_contr_center`, `ra_contr_width`: Right atrium contraction amplitude fraction, center, and width

Usage
Create with keyword overrides and pass as `physiology` to `generate_cardiac_signals` to customize volumes and modulations.

# Example
```julia
phys = CardiacPhysiology(lv_edv=130.0, lv_esv=55.0, rv_edv=140.0, rv_esv=65.0)
t, vols = generate_cardiac_signals(10.0, 500.0; heart_rate = 70.0, physiology=phys)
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
    generate_cardiac_signals(duration=10.0, fs=50.0; heart_rate=70.0, physiology::CardiacPhysiology=CardiacPhysiology()) -> (Vector{Float64}, NamedTuple)

Simulate cardiac chamber volumes (mL) for left/right ventricles and atria.

# Arguments
- `duration::Real=10.0`: Duration of signal in seconds
- `fs::Real=50.0`: Sampling frequency in Hz

# Keywords
- `heart_rate::Real=70.0`: Beats per minute
- `physiology::CardiacPhysiology=CardiacPhysiology()`: Optional physiology constants

# Returns
- Tuple of (time_vector, volumes::NamedTuple{(:lv,:rv,:la,:ra)}) where each field is Vector{Float64}

# Description
- Generates four periodic time series of chamber volumes in milliliters.
- The ventricles are high during diastole and low during systole; atria are approximately in opposite phase.
- Default physiology constants are set to plausible values but can be tuned via `physiology`.
- It includes slight heart rate variability, amplitude modulation, and baseline wander.

# Example
```julia
t, vols = generate_cardiac_signals(10.0, 500.0; heart_rate = 70.0)
# vols.lv, vols.rv, vols.la, vols.ra are in mL
```
"""
function generate_cardiac_signals(
        duration = 10.0, fs = 50.0;
        heart_rate::Real = 70.0, physiology::CardiacPhysiology = CardiacPhysiology()
    )
    t = collect(signal_times(duration, fs))
    isfinite(heart_rate) && heart_rate > 0 || throw(ArgumentError("heart_rate must be positive and finite"))

    # Heart rate in Hz and cycle period
    hr_hz = heart_rate / 60.0
    T = 1.0 / hr_hz
    # Slight variation in heart rate over time
    t_var = t .+ physiology.hr_var_amp .* sin.(2π .* physiology.hr_var_freq .* t)
    # Phase in [0,1) for each sample
    ϕ = (t_var .% T) ./ T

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
