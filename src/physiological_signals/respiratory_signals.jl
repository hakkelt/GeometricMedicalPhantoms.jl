"""
RespiratoryPhysiology

Physiology constants controlling simulated respiratory signal (liters).

Fields
- `min_volume`, `max_volume`: Lung volumes in liters that the deepest breaths reach
- `asym_amp`: Amplitude of asymmetry harmonic (fraction of main amplitude)
- `amp_mod_amp`, `amp_mod_freq`: Amplitude modulation amplitude (fraction) and frequency (Hz)
- `rr_var_amp`, `rr_var_freq`: Respiratory rate variability amplitude (fraction of base) and frequency (Hz)

Usage
Create with keyword overrides and pass as `physiology` to `generate_respiratory_signal`.
"""
Base.@kwdef struct RespiratoryPhysiology
    min_volume::Float64 = 2.4
    max_volume::Float64 = 3.0
    asym_amp::Float64 = 0.2
    amp_mod_amp::Float64 = 0.15
    amp_mod_freq::Float64 = 0.05
    rr_var_amp::Float64 = 0.03
    rr_var_freq::Float64 = 0.03
    RespiratoryPhysiology(args...) = check_parameters(new(args...))
end

function check_parameters(p::RespiratoryPhysiology)
    0 < p.min_volume <= p.max_volume < Inf || throw(ArgumentError("the lung volumes must satisfy 0 < min_volume <= max_volume"))
    return p
end

"""
    generate_respiratory_signal(duration=10.0, fs=50.0; respiratory_rate=15.0, physiology::RespiratoryPhysiology=RespiratoryPhysiology()) -> (Vector{Float64}, Vector{Float64})

Generate a simplified respiratory signal in liters.

# Arguments
- `duration::Real=10.0`: Duration of signal in seconds
- `fs::Real=50.0`: Sampling frequency in Hz

# Keywords
- `respiratory_rate::Real=15.0`: Breaths per minute
- `physiology::RespiratoryPhysiology=RespiratoryPhysiology()`: Optional physiology constants

# Returns
- Tuple of (time_vector, respiratory_signal_liters)

# Description
Generates a synthetic respiratory signal with:
- Sinusoidal breathing pattern
- Asymmetric inspiration/expiration
- Amplitude modulation (breathing depth variation)

The signal starts at the middle of the volume range. The value at a time point does not depend on `duration`, and only
the deepest breaths reach `min_volume` and `max_volume`.

# Example
```julia
t, resp_L = generate_respiratory_signal(60.0, 50.0; respiratory_rate = 15.0)
# resp_L is in liters
```
"""
function generate_respiratory_signal(duration = 10.0, fs = 50.0; respiratory_rate::Real = 15.0, physiology::RespiratoryPhysiology = RespiratoryPhysiology())
    t = signal_times(duration, fs)
    check_positive(respiratory_rate, "respiratory_rate")

    # Respiratory rate in Hz
    rr_hz = respiratory_rate / 60.0

    # Slight sinusoidal variation in respiratory rate via phase modulation
    θ = 2π .* rr_hz .* modulated_time(t, physiology.rr_var_amp, physiology.rr_var_freq)

    # Main respiratory component with asymmetric harmonic
    resp = sin.(θ) .+ physiology.asym_amp .* sin.(2 .* θ)

    # Add slight variation in amplitude (breathing depth changes)
    resp .*= 1.0 .+ physiology.amp_mod_amp .* sin.(2π .* physiology.amp_mod_freq .* t)

    # Map the range that the deepest breaths can reach to [min_volume, max_volume]
    # Modulation with a frequency of zero does not change the depth.
    modulation = iszero(physiology.amp_mod_freq) ? 0.0 : abs(physiology.amp_mod_amp)
    peak = waveform_peak(physiology.asym_amp) * (1 + modulation)
    middle = (physiology.min_volume + physiology.max_volume) / 2
    resp_liters = middle .+ (physiology.max_volume - physiology.min_volume) / 2 .* clamp.(resp ./ peak, -1, 1)

    return collect(t), resp_liters
end

# Largest value of sin(θ) + a * sin(2θ). The smallest one is its negative. The derivative is zero where
# 4a * cos(θ)^2 + cos(θ) - 2a = 0.
function waveform_peak(a::Float64)
    c = 4 * abs(a) / (1 + sqrt(1 + 32 * a^2))
    return sqrt(1 - c^2) * (1 + 2 * abs(a) * c)
end
