"""
    RespiratoryPhysiology(; min_volume=2.4, max_volume=3.0, ...)

Parameters of the simulated breathing, for the keyword `physiology` of [`generate_respiratory_signal`](@ref). The volumes
must satisfy `0 < min_volume <= max_volume`. The torso phantom accepts lung volumes from 1.2 to 6 L.

# Fields
- `min_volume`, `max_volume`: Lung volumes in liters that the deepest breaths reach (default: 2.4 and 3.0)
- `asym_amp`: Amplitude of the harmonic that makes inspiration and expiration different, as a fraction of the main
  amplitude (default: 0.2)
- `amp_mod_amp`, `amp_mod_freq`: Amplitude (fraction) and frequency (Hz) of the variation of the breathing depth
  (default: 0.15 and 0.05)
- `rr_var_amp`, `rr_var_freq`: Amplitude (fraction) and frequency (Hz) of the variation of the respiratory rate
  (default: 0.03 and 0.03)

# Example
```julia
deep_breathing = RespiratoryPhysiology(min_volume = 2.0, max_volume = 5.0)
t, volume = generate_respiratory_signal(30.0, 10.0; respiratory_rate = 8, physiology = deep_breathing)
```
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
    generate_respiratory_signal(duration=10.0, fs=50.0; respiratory_rate=15.0, physiology=RespiratoryPhysiology()) -> (t, volume)

Simulate the lung volume during breathing.

# Arguments
- `duration::Real`: Duration of the signal in seconds
- `fs::Real`: Sampling frequency in Hz

# Keywords
- `respiratory_rate::Real`: Breaths per minute
- `physiology::RespiratoryPhysiology`: Lung volumes and variability, see [`RespiratoryPhysiology`](@ref)

# Returns
- `t`: Vector of the time points in seconds, from 0 to `duration - 1/fs`
- `volume`: Vector of the lung volumes in liters, which [`create_torso_phantom`](@ref) and [`torso_spins`](@ref) accept as
  `respiratory_signal`

# Description
The signal is a sinusoid with a harmonic that makes inspiration and expiration different. The breathing depth and the
respiratory rate vary slowly. The signal starts at the middle of the volume range. The value at a time point does not
depend on `duration`, and only the deepest breaths reach `min_volume` and `max_volume`.

An `ArgumentError` is thrown if `duration`, `fs` or `respiratory_rate` is not positive, or if `duration` is shorter than
one sample.

# Example
```jldoctest
julia> using GeometricMedicalPhantoms

julia> t, volume = generate_respiratory_signal(60.0, 50.0; respiratory_rate = 12.0);

julia> length(volume), last(t)
(3000, 59.98)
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
