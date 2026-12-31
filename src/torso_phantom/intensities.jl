"""
    TorsoIntensities(; lung=0.08, heart=0.65, ...)
    TorsoIntensities(values...)

Intensities of the tissues in the torso phantom, as keywords or as 11 values in the order of the fields. The defaults give
a good contrast and do not represent physical quantities. With values of type `Bool`, the object is a mask, see
[`TorsoMask`](@ref).

# Fields
- `lung`: Lung tissue (default: 0.08)
- `heart`: Heart muscle (default: 0.65)
- `vessels_blood`: Blood in the vessels (default: 1.0)
- `bones`: Bones (default: 0.85)
- `liver`: Liver (default: 0.55)
- `stomach`: Stomach (default: 0.9)
- `body`: Other tissues of the body (default: 0.25)
- `lv_blood`: Blood in the left ventricle (default: 0.98)
- `rv_blood`: Blood in the right ventricle (default: 0.99)
- `la_blood`: Blood in the left atrium (default: 0.97)
- `ra_blood`: Blood in the right atrium (default: 0.96)
"""
Base.@kwdef struct TorsoIntensities{T <: Number}
    lung::T = 0.08
    heart::T = 0.65
    vessels_blood::T = 1.0
    bones::T = 0.85
    liver::T = 0.55
    stomach::T = 0.9
    body::T = 0.25
    lv_blood::T = 0.98
    rv_blood::T = 0.99
    la_blood::T = 0.97
    ra_blood::T = 0.96
end

TorsoIntensities(values::Vararg{Number, 11}) = TorsoIntensities{common_type(values...)}(values...)

TorsoIntensities{Bool}(; kwargs...) = mask_from_keywords(TorsoIntensities{Bool}, values(kwargs))

"""
    TorsoMask(; kwargs...)

Select tissues of the torso phantom, with the names of the fields of [`TorsoIntensities`](@ref) as keywords. No
tissue is selected by default. With the result in place of the intensities, [`create_torso_phantom`](@ref) returns
a mask that is `true` in the selected tissues.

# Example
```julia
lung_mask = TorsoMask(lung=true)
blood_mask = TorsoMask(lv_blood=true, rv_blood=true, la_blood=true, ra_blood=true, vessels_blood=true)
```
"""
TorsoMask(; kwargs...) = TorsoIntensities{Bool}(; kwargs...)

@inline get_intensity(ti::TorsoIntensities, field::Symbol) = MaskingIntensityValue(getfield(ti, field))
