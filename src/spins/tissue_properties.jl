"""
    AbstractTissueProperties

Supertype of the per-phantom collections of [`TissueProperties`](@ref): one entry for every tissue of
the phantom.
"""
abstract type AbstractTissueProperties end

"""
    TissueProperties(; ρ, T1, T2, T2s=T2, shift_ppm=0.0)

MR properties of one tissue. The package has no default values, because relaxation times depend on
the field strength.

# Keywords
- `ρ::Real`: Proton density (relative, non-negative). [`koma_phantom`](@ref) leaves out the spins of tissues with `ρ = 0`.
- `T1::Real`, `T2::Real`, `T2s::Real`: Relaxation times in seconds, positive
- `shift_ppm::Real`: Chemical shift relative to water in ppm (about -3.5 for fat)

# Example
```julia
TissueProperties(ρ = 0.8, T1 = 1.0, T2 = 0.05)
```
"""
struct TissueProperties
    ρ::Float64
    T1::Float64
    T2::Float64
    T2s::Float64
    shift_ppm::Float64
    function TissueProperties(ρ, T1, T2, T2s, shift_ppm)
        isfinite(ρ) && ρ >= 0 || throw(ArgumentError("ρ must be finite and non-negative, got $ρ"))
        for (name, value) in (("T1", T1), ("T2", T2), ("T2s", T2s))
            value > 0 || throw(ArgumentError("$name must be positive, got $value"))
        end
        isfinite(shift_ppm) || throw(ArgumentError("shift_ppm must be finite, got $shift_ppm"))
        return new(ρ, T1, T2, T2s, shift_ppm)
    end
end
TissueProperties(; ρ, T1, T2, T2s = T2, shift_ppm = 0.0) = TissueProperties(ρ, T1, T2, T2s, shift_ppm)

"""
    TorsoTissueProperties(; lung, heart, vessels_blood, bones, liver, stomach, body, lv_blood, rv_blood, la_blood, ra_blood)

[`TissueProperties`](@ref) of every tissue of the torso phantom. All keywords are required.
"""
Base.@kwdef struct TorsoTissueProperties <: AbstractTissueProperties
    lung::TissueProperties
    heart::TissueProperties
    vessels_blood::TissueProperties
    bones::TissueProperties
    liver::TissueProperties
    stomach::TissueProperties
    body::TissueProperties
    lv_blood::TissueProperties
    rv_blood::TissueProperties
    la_blood::TissueProperties
    ra_blood::TissueProperties
end

"""
    SheppLoganTissueProperties(; skull, brain, right_big, left_big, top, middle_high, bottom_left, middle_low, bottom_center, bottom_right, extra_1, extra_2)

[`TissueProperties`](@ref) of every ellipsoid of the Shepp-Logan phantom. All keywords are required.
Where ellipsoids overlap, the one listed last determines the tissue.
"""
Base.@kwdef struct SheppLoganTissueProperties <: AbstractTissueProperties
    skull::TissueProperties
    brain::TissueProperties
    right_big::TissueProperties
    left_big::TissueProperties
    top::TissueProperties
    middle_high::TissueProperties
    bottom_left::TissueProperties
    middle_low::TissueProperties
    bottom_center::TissueProperties
    bottom_right::TissueProperties
    extra_1::TissueProperties
    extra_2::TissueProperties
end

"""
    TubesTissueProperties(; outer_cylinder, tube_wall, tube_fillings)

[`TissueProperties`](@ref) of the tubes phantom; `tube_fillings` is a vector with one entry per tube. All
keywords are required.
"""
Base.@kwdef struct TubesTissueProperties <: AbstractTissueProperties
    outer_cylinder::TissueProperties
    tube_wall::TissueProperties
    tube_fillings::Vector{TissueProperties}
    TubesTissueProperties(outer_cylinder, tube_wall, tube_fillings) = new(outer_cylinder, tube_wall, collect(tube_fillings))
end

# The default methods compare the vector by identity.
Base.:(==)(a::TubesTissueProperties, b::TubesTissueProperties) =
    a.outer_cylinder == b.outer_cylinder && a.tube_wall == b.tube_wall && a.tube_fillings == b.tube_fillings
Base.hash(props::TubesTissueProperties, h::UInt) =
    hash(props.tube_fillings, hash(props.tube_wall, hash(props.outer_cylinder, hash(:TubesTissueProperties, h))))

tissue_names(::Type{P}) where {P <: AbstractTissueProperties} = collect(Symbol, fieldnames(P))
tissue_names(props::AbstractTissueProperties) = tissue_names(typeof(props))
tissue_names(::Type{TubesTissueProperties}, n_tubes::Integer) =
    Symbol[:outer_cylinder; :tube_wall; [Symbol(:tube_filling_, i) for i in 1:n_tubes]]
tissue_names(props::TubesTissueProperties) = tissue_names(TubesTissueProperties, length(props.tube_fillings))

tissue_list(props::AbstractTissueProperties) =
    TissueProperties[getfield(props, name) for name in fieldnames(typeof(props))]
tissue_list(props::TubesTissueProperties) =
    TissueProperties[props.outer_cylinder; props.tube_wall; props.tube_fillings]
