# Displacement along every axis, in meters, that takes a spin out of the body and of any slice through it
const RESERVOIR_OFFSET = 0.5
const BLOOD_LEVELS = 12

"""
Let blood enter and leave the beating chambers, so that its spin density stays constant.

Every chamber gets enough spins for its largest volume. While the chamber is smaller, a part of them,
spread evenly over the chamber, waits in a reservoir outside the body. `chamber_scales` are the linear
sizes of the left and right ventricle and the left and right atrium over the time points `t`,
relative to the reference state, and `spacing` is the distance between the spins in meters.
"""
function add_blood_inflow(spins::SpinPhantom{T}, chamber_scales, t::Vector{T}, spacing::NTuple{3, Float64}) where {T}
    host = collect(1:length(spins))
    chambers = NTuple{3, Vector{Float64}}[]  # filling levels, filling over time, and threshold of every spin
    for (name, scales) in zip((:lv_blood, :rv_blood, :la_blood, :ra_blood), chamber_scales)
        members = findall(==(findfirst(==(name), spins.tissue_names)), spins.tissue)
        largest = maximum(scales)^3
        (isempty(members) || minimum(scales)^3 == largest) && continue
        extra = round(Int, length(members) * (largest - 1))
        added = length(host) .+ (1:extra)
        append!(host, members[mod1(cld(j * length(members), extra), length(members))] for j in 1:extra)
        # A spin is in the chamber while the filling exceeds its threshold. The golden ratio sequence
        # spreads the thresholds evenly over neighboring spins.
        threshold = fill(-1.0, length(host))
        for (j, n) in enumerate(Iterators.flatten((members, added)))
            threshold[n] = mod(j * 0.6180339887498949, 1)
        end
        filling = scales .^ 3 ./ largest
        push!(chambers, (collect(range(minimum(filling), 1, length = BLOOD_LEVELS)), filling, threshold))
    end
    isempty(chambers) && return spins

    n = length(spins)
    # Additional spins sit at evenly distributed offsets (R3 sequence) around the spin they were copied from.
    offset(d, i) = i <= n ? 0.0 : (mod(i * (0.8191725133961645, 0.6710436067037893, 0.5497004779019703)[d], 1) - 0.5) * spacing[d]
    x, y, z = ntuple(d -> T[(spins.x, spins.y, spins.z)[d][host[i]] + offset(d, i) for i in eachindex(host)], Val(3))
    motion = [SpinMotion{T}(m.dx[host, :], m.dy[host, :], m.dz[host, :], m.t, m.t_unit) for m in spins.motion]
    for (levels, filling, threshold) in chambers
        parked = zeros(T, length(host), BLOOD_LEVELS)
        for (k, level) in pairs(levels), i in eachindex(threshold)
            threshold[i] >= level && (parked[i, k] = RESERVOIR_OFFSET)
        end
        push!(motion, SpinMotion{T}(parked, parked, parked, staircase(t, filling)...))
    end
    return SpinPhantom{T}(x, y, z, spins.tissue[host], spins.tissue_names, motion)
end

# Time curve that jumps between the filling levels halfway between the time points, so that no spin
# lingers between the chamber and the reservoir.
function staircase(t::Vector{T}, filling::Vector{Float64}) where {T}
    lowest = minimum(filling)
    unit = T[round((f - lowest) / (1 - lowest) * (BLOOD_LEVELS - 1)) / (BLOOD_LEVELS - 1) for f in filling]
    times, values = [t[1]], [unit[1]]
    for k in 2:length(t)
        unit[k] == unit[k - 1] && continue
        middle = (t[k - 1] + t[k]) / 2
        after = min(max(middle + T(1.0e-5), nextfloat(middle, 2)), t[k])
        middle > times[end] && after > middle || continue
        append!(times, (middle, after))
        append!(values, (values[end], unit[k]))
    end
    if t[end] > times[end]
        push!(times, t[end])
        push!(values, values[end])
    end
    return times, values
end
