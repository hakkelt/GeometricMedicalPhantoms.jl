const TORSO_SCALE_CM = TORSO_REFERENCE_FOV_CM / 2

"""
    torso_spins(nx::Int, ny::Int, nz::Int; fov=(30, 30, 30), center=(0, 0, 0), respiratory_signal=nothing, cardiac_volumes=nothing, time=nothing, respiratory_states=9, blood_inflow=true, eltype=Float32) -> SpinPhantom

Place one spin at the center of every voxel inside the torso phantom, and compute the trajectories the spins
follow during breathing and heartbeat. Voxels outside the body have no spins.

# Keywords
- `fov`: Size of the spin grid in cm
- `center`: Center of the spin grid in cm. Together with `fov` it selects a slab; make the slab thick
  enough that the tissue passing through the imaged slice during the motion is included.
- `respiratory_signal`: Lung volume over time, between 1.2 and 6 L, see [`generate_respiratory_signal`](@ref)
- `cardiac_volumes`: Named tuple of the chamber volumes `lv`, `rv`, `la` and `ra` over time, between 30 and 250 mL for the
  ventricles and between 10 and 100 mL for the atria, see [`generate_cardiac_signals`](@ref). It must have as many
  samples as `respiratory_signal`. If only one of the two is given, the other volumes are constant.
- `time`: Time points of the signals in seconds, strictly increasing. Required for signals with more
  than one sample. Before the first and after the last time point the phantom stands still, so the
  signals should cover the whole pulse sequence.
- `respiratory_states`: Number of lung volumes between which the respiratory displacement is
  interpolated linearly, at least 2
- `blood_inflow`: If `true`, blood spins enter and leave the beating chambers and the spin density of
  blood stays constant. If `false`, it rises when a chamber contracts and falls when it fills.
- `eltype`: Floating-point type of the positions and displacements

# Description
Without motion, the spins reproduce the voxels of [`create_torso_phantom`](@ref) for the same signals.
With motion, the spins start from a reference state with the mid-range lung volume and the mean chamber
volumes of the signals. Tissue interfaces follow the moving shapes of the phantom and the displacement is
interpolated smoothly between them.

With `blood_inflow`, a beating chamber has more spins than voxels, enough for its largest volume. While
it is smaller, the surplus waits outside the body, displaced by 0.5 m along every axis. The other
tissues have a constant number of spins although their volumes in the phantom change slightly, so
their spin density varies.

# Example
```julia
t, resp = generate_respiratory_signal(5.0, 50.0; respiratory_rate = 15.0)
_, volumes = generate_cardiac_signals(5.0, 50.0; heart_rate = 70.0)
spins = torso_spins(64, 64, 64; respiratory_signal = resp, cardiac_volumes = volumes, time = t)
```
"""
function torso_spins(
        nx::Int, ny::Int, nz::Int; fov = (30, 30, 30), center = (0, 0, 0), respiratory_signal = nothing,
        cardiac_volumes = nothing, time = nothing, respiratory_states::Integer = 9,
        blood_inflow::Bool = true, eltype::Type{T} = Float32
    ) where {T <: AbstractFloat}
    respiratory_states >= 2 || throw(ArgumentError("respiratory_states must be at least 2, got $respiratory_states"))
    fov_cm = check_grid((nx, ny, nz), fov)
    axes_cm = spin_axes((nx, ny, nz), fov_cm, center)
    signal, scales = torso_motion(respiratory_signal, cardiac_volumes)
    t = motion_times(T, time, length(signal))
    chamber_scales = ntuple(c -> [s.cavity[c] for s in scales], Val(4))
    lung_volume = [lung_shape_volume(Float64(v), s) for (v, s) in zip(signal, scales)]

    reference_volume = sum(extrema(lung_volume)) / 2
    reference_scales = mean_cardiac_scales(scales)
    # The intensity of each tissue is its index.
    ids = TorsoIntensities((1.0:fieldcount(TorsoIntensities))...)
    owner, tissue = shape_owners(axes_cm, TORSO_SCALE_CM) do ctx
        draw_torso_shapes!(ctx, reference_volume, reference_scales, ids)
    end

    # The displacement is linear in the poses of the shapes. These parts change the poses independently of
    # each other, so their displacements add up.
    background = [s.background for s in scales]
    states(curve, n) = range(minimum(curve), maximum(curve), length = n)
    parts = [(lung_volume, [torso_poses(v, reference_scales) for v in states(lung_volume, respiratory_states)])]
    for c in 1:4
        poses = [torso_poses(reference_volume, chamber_only(reference_scales, c, s)) for s in states(chamber_scales[c], CHAMBER_STATES)]
        push!(parts, (chamber_scales[c], poses))
    end
    heart(s) = CardiacScales(reference_scales.cavity, reference_scales.wall, s)
    push!(parts, (background, [torso_poses(reference_volume, heart(s)) for s in states(background, BACKGROUND_STATES)]))
    filter!(part -> maximum(part[1]) > minimum(part[1]), parts)

    motion = SpinMotion{T}[]
    if !isempty(parts)
        solver = DisplacementSolver(owner, tissue, axes_cm, fov_cm, TORSO_SCALE_CM)
        reference = torso_poses(reference_volume, reference_scales)
        u = zeros(3, length(solver.points))
        for (curve, poses) in parts
            fields = displacement_arrays(T, u, length(poses))
            for (k, target) in pairs(poses)
                solve_displacement!(u, solver, reference, target; warm_start = k > 1)
                store_displacement!(fields, k, u)
            end
            push!(motion, SpinMotion{T}(fields..., t, unit_signal(T, curve)))
        end
    end
    spins = spin_phantom(T, owner, tissue, axes_cm, tissue_names(TorsoTissueProperties), motion)
    blood_inflow || return spins
    relative_scales = map((s, reference) -> s ./ reference, chamber_scales, reference_scales.cavity)
    return add_blood_inflow(spins, relative_scales, t, ntuple(d -> fov_cm[d] / size(owner, d) / CM_PER_M, Val(3)))
end

# Number of chamber sizes between which the displacement is interpolated. The wall is not a linear function of
# the cavity, but with 3 states the interpolation error stays far below the voxel size.
const CHAMBER_STATES = 3
# The poses are linear in the size of the background.
const BACKGROUND_STATES = 2

# Heart with the mean volume of every chamber over the frames
mean_cardiac_scales(scales::Vector{CardiacScales}) =
    cardiac_scales(ntuple(c -> cbrt(sum(s -> s.cavity[c]^3, scales) / length(scales)), Val(4)))

# Heart with one chamber resized and everything else, including the background, in the reference state
function chamber_only(reference::CardiacScales, chamber::Int, scale::Float64)
    s = cardiac_scales(ntuple(c -> c == chamber ? scale : reference.cavity[c], Val(4)))
    return CardiacScales(s.cavity, s.wall, reference.background)
end

function motion_times(::Type{T}, time, nt::Int) where {T}
    if isnothing(time)
        nt == 1 || throw(ArgumentError("`time` is required for signals with more than one sample"))
        return T[0]
    end
    length(time) == nt || throw(ArgumentError("`time` must have as many elements as the signals ($nt), got $(length(time))"))
    t = T.(collect(time))
    all(isfinite, t) && issorted(t; lt = <=) || throw(ArgumentError("`time` must be finite and strictly increasing in $T precision"))
    return t
end

function unit_signal(::Type{T}, signal::Vector{Float64}) where {T}
    lowest, highest = extrema(signal)
    return T[(s - lowest) / (highest - lowest) for s in signal]
end

displacement_arrays(::Type{T}, u::Matrix{Float64}, nstates::Integer) where {T} =
    ntuple(_ -> Matrix{T}(undef, size(u, 2), nstates), Val(3))

# Column `k` of the displacements, converted to meters
function store_displacement!(fields::NTuple{3, Matrix{T}}, k::Int, u::Matrix{Float64}) where {T}
    for d in 1:3, n in axes(u, 2)
        fields[d][n, k] = u[d, n] * TORSO_SCALE_CM / CM_PER_M
    end
    return nothing
end

# Same drawing order as `create_torso_phantom`: the static bones cover everything else.
function draw_torso_shapes!(ctx, lung_volume::Float64, scales::CardiacScales, ti::TorsoIntensities)
    draw_torso_static_shapes!(ctx, ti)
    draw_dynamic_shapes!(ctx, motion_parameters(lung_volume, scales), ti)
    draw_static_bones!(ctx, get_intensity(ti, :bones))
    return nothing
end

function torso_poses(lung_volume::Float64, scales::CardiacScales)
    ctx = PoseContext(ShapePose[])
    draw_torso_shapes!(ctx, lung_volume, scales, TorsoIntensities())
    return ctx.poses
end
