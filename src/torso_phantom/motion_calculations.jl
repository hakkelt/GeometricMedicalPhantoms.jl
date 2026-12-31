# Linear sizes of the heart shapes relative to the reference chamber volumes. The chambers are in the order
# LV, RV, LA, RA.
struct CardiacScales
    cavity::NTuple{4, Float64}
    wall::NTuple{4, Float64}
    background::Float64
end

# Normalized radii of the shape that encloses the heart, at the reference chamber volumes. They are 1.35,
# 1.35 * 0.8 and 1.65 times the largest radii of the wall of the left ventricle (0.251 and 0.242).
const HEART_BACKGROUND_RADII = (0.33885, 0.27108, 0.3993)

Base.@kwdef struct TorsoMotionModel
    static_lung_volume::Float64 = 2.7
    lung_scale_poly::NTuple{4, Float64} = (0.598, 0.842, -0.175, -0.0320625)
    diaphragm_scale_poly::NTuple{4, Float64} = (1.819140625, 0.831375, -1.7111875, 1.24575)
    normal_resp_min::Float64 = 1.2
    normal_resp_max::Float64 = 6.0
    y_offset_base::Float64 = -0.4
    body_scale_offset::Float64 = 0.4
    body_scale_gain::Float64 = 0.63
    diaphragm_motion_gain::Float64 = -0.5
    y_offset_body_scale::Float64 = 0.45
    viscera_y_offset_scale::Float64 = 0.8
    viscera_xy_resp_gain::Float64 = 0.04
    # Reference volumes in liters: those of the drawn chambers and the heart background at a scale of 1
    chamber_volumes::NTuple{4, Float64} = (0.0774, 0.0885, 0.0393, 0.0394)
    heart_background_volume::Float64 = 0.567
    # Share of the cavity in the volume enclosed by the wall of each chamber, tuned to keep the visible
    # myocardium volume constant although the shapes overlap
    cavity_fractions::NTuple{4, Float64} = (0.51, 0.6, 0.85, 0.77)
end

const DEFAULT_TORSO_MOTION_MODEL = TorsoMotionModel()
const TORSO_REFERENCE_FOV_CM = 30.0

# Volumes that the drawn lungs (in liters) and chambers (in mL, in the order LV, RV, LA, RA) can follow
const LUNG_VOLUME_RANGE = (DEFAULT_TORSO_MOTION_MODEL.normal_resp_min, DEFAULT_TORSO_MOTION_MODEL.normal_resp_max)
const CHAMBER_VOLUME_RANGES = ((30, 250), (30, 250), (10, 100), (10, 100))
const LUNG_VOLUME_ERROR =
    "the respiratory signal must be the lung volume in liters, between $(LUNG_VOLUME_RANGE[1]) and $(LUNG_VOLUME_RANGE[2]) L"
const CHAMBER_VOLUME_ERROR = "the cardiac volumes must be between $(join(CHAMBER_VOLUME_RANGES[1], " and ")) mL for the ventricles " *
    "and between $(join(CHAMBER_VOLUME_RANGES[3], " and ")) mL for the atria"

"""
Helper function to set default motion signals and validate inputs.
Returns validated (respiratory_signal, cardiac_volumes, nt).
"""
function setup_and_validate_motion_signals(
        respiratory_signal, cardiac_volumes;
        motion_model::TorsoMotionModel = DEFAULT_TORSO_MOTION_MODEL
    )
    if !isnothing(cardiac_volumes)
        for f in (:lv, :rv, :la, :ra)
            hasproperty(cardiac_volumes, f) || throw(ArgumentError("cardiac_volumes must have the fields :lv, :rv, :la, and :ra"))
        end
    end
    nt = !isnothing(respiratory_signal) ? length(respiratory_signal) : !isnothing(cardiac_volumes) ? length(cardiac_volumes.lv) : 1
    # The time frames are counted from 1, whatever the indices of the signals are.
    isnothing(respiratory_signal) || (respiratory_signal = collect(respiratory_signal))
    isnothing(cardiac_volumes) || (
        cardiac_volumes = (
            lv = collect(cardiac_volumes.lv), rv = collect(cardiac_volumes.rv),
            la = collect(cardiac_volumes.la), ra = collect(cardiac_volumes.ra),
        )
    )
    # Without a signal, the lungs or the heart do not move.
    isnothing(respiratory_signal) && (respiratory_signal = fill(motion_model.static_lung_volume, nt))
    isnothing(cardiac_volumes) && (cardiac_volumes = constant_cardiac_volumes(nt, motion_model))
    nt >= 1 || throw(ArgumentError("the motion signals are empty"))
    # Validate lengths
    for (f, (low, high)) in zip((:lv, :rv, :la, :ra), CHAMBER_VOLUME_RANGES)
        volumes = getfield(cardiac_volumes, f)
        length(volumes) == nt || throw(ArgumentError("respiratory_signal and cardiac_volumes must have the same length"))
        all(v -> low <= v <= high, volumes) || throw(ArgumentError(CHAMBER_VOLUME_ERROR))
    end
    all(v -> LUNG_VOLUME_RANGE[1] <= v <= LUNG_VOLUME_RANGE[2], respiratory_signal) || throw(ArgumentError(LUNG_VOLUME_ERROR))

    return (respiratory_signal, cardiac_volumes, nt)
end

const ML_PER_L = 1000

# The reference chamber volumes in mL for `nt` frames
function constant_cardiac_volumes(nt::Int, motion_model::TorsoMotionModel)
    lv, rv, la, ra = map(v -> fill(v * ML_PER_L, nt), motion_model.chamber_volumes)
    return (; lv, rv, la, ra)
end

"""
Helper function to precompute the cardiac scale factors of every frame.
"""
function precompute_cardiac_scales(cardiac_volumes, nt::Int)
    cavities = map((:lv, :rv, :la, :ra), DEFAULT_TORSO_MOTION_MODEL.chamber_volumes) do chamber, reference
        volumes = getfield(cardiac_volumes, chamber)
        return cbrt.(volumes ./ (reference * ML_PER_L))
    end
    return [cardiac_scales(map(s -> Float64(s[m]), cavities)) for m in 1:nt]
end

# The lung volume and the scales of the heart in every frame
function torso_motion(respiratory_signal, cardiac_volumes)
    signal, volumes, nt = setup_and_validate_motion_signals(respiratory_signal, cardiac_volumes)
    return signal, precompute_cardiac_scales(volumes, nt)
end

"""
Scales of the heart shapes for the given cavity scales.

The myocardium and the tissue around it keep their volumes: the walls and the background enclose as much
additional volume as the cavities gain.
"""
function cardiac_scales(cavity::NTuple{4, Float64}; motion_model::TorsoMotionModel = DEFAULT_TORSO_MOTION_MODEL)
    wall = map((s, fraction) -> cbrt(1 + fraction * (s^3 - 1)), cavity, motion_model.cavity_fractions)
    background = cbrt(1 + blood_volume_change(cavity; motion_model) / motion_model.heart_background_volume)
    return CardiacScales(cavity, wall, background)
end

"""
Blood volume in the drawn chambers, in liters, minus the reference chamber volumes.
"""
blood_volume_change(cavity::NTuple{4, Float64}; motion_model::TorsoMotionModel = DEFAULT_TORSO_MOTION_MODEL) =
    sum(motion_model.chamber_volumes .* (cavity .^ 3 .- 1))

"""
Volume of the lung shapes in liters, including the space that the heart takes from them.

The heart displaces as much additional lung volume as its chambers gain, so adding the blood volume
change makes the visible lung volume follow the respiratory signal during the heartbeat.
"""
lung_shape_volume(respiratory_signal_val::Real, scales::CardiacScales; motion_model::TorsoMotionModel = DEFAULT_TORSO_MOTION_MODEL) =
    respiratory_signal_val + blood_volume_change(scales.cavity; motion_model)

"""
Helper function to calculate motion parameters for a given time frame.
Returns a NamedTuple with all motion-related parameters.
"""
function calculate_motion_parameters(
        respiratory_signal_val::Real, scales::CardiacScales;
        motion_model::TorsoMotionModel = DEFAULT_TORSO_MOTION_MODEL
    )
    return motion_parameters(lung_shape_volume(respiratory_signal_val, scales; motion_model), scales; motion_model)
end

function motion_parameters(
        lung_volume::Real, scales::CardiacScales; motion_model::TorsoMotionModel = DEFAULT_TORSO_MOTION_MODEL
    )
    # Cubic coefficients are tuned to match the phantom's lung and diaphragm motion.
    a0, a1, a2, a3 = motion_model.lung_scale_poly
    b0, b1, b2, b3 = motion_model.diaphragm_scale_poly
    resp_normal_range = motion_model.normal_resp_max - motion_model.normal_resp_min

    resp_norm = (lung_volume - motion_model.normal_resp_min) / resp_normal_range
    rn = resp_norm
    scale = a0 + a1 * rn + a2 * rn^2 + a3 * rn^3
    lower_rz_scale = b0 + b1 * rn + b2 * rn^2 + b3 * rn^3

    body_scale = motion_model.body_scale_offset + motion_model.body_scale_gain * scale
    diaphragm_up = motion_model.diaphragm_motion_gain * (lower_rz_scale - 1.0)
    y_offset = motion_model.y_offset_base + body_scale * motion_model.y_offset_body_scale
    y_offset_visc = y_offset * motion_model.viscera_y_offset_scale
    xy_visc_scale = 1.0 + motion_model.viscera_xy_resp_gain * resp_norm

    return (
        scale = scale,
        lower_rz_scale = lower_rz_scale,
        body_scale = body_scale,
        diaphragm_up = diaphragm_up,
        y_offset = y_offset,
        y_offset_visc = y_offset_visc,
        heart = scales,
        xy_visc_scale = xy_visc_scale,
    )
end

"""
Type-stable dynamic shape drawing: calls each `draw_*!` function in order.
No tuple assembly or splatting — each anatomical group is drawn directly.
"""
function draw_dynamic_shapes!(ctx, motion_params::NamedTuple, ti::TorsoIntensities)
    draw_torso_dynamic_parts!(ctx, motion_params.body_scale, motion_params.y_offset, ti)
    draw_lungs!(
        ctx, motion_params.scale, motion_params.diaphragm_up,
        motion_params.lower_rz_scale, motion_params.y_offset, ti
    )
    draw_heart_background!(ctx, motion_params.heart.background, motion_params.y_offset_visc, ti)
    draw_vessels!(ctx, motion_params.y_offset, ti)
    draw_heart_chambers!(ctx, motion_params.heart, motion_params.y_offset_visc, ti)
    draw_ribs!(ctx, motion_params.body_scale, motion_params.body_scale, motion_params.y_offset, ti)
    draw_liver!(ctx, motion_params.diaphragm_up, motion_params.y_offset_visc, motion_params.xy_visc_scale, ti)
    draw_stomach!(ctx, motion_params.diaphragm_up, motion_params.y_offset_visc, motion_params.xy_visc_scale, ti)
    return nothing
end
