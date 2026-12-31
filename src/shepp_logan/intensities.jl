"""
    SheppLoganIntensities(; skull=2.0, brain=-0.98, ...)
    SheppLoganIntensities(values...)

Intensities of the 12 ellipsoids of the Shepp-Logan phantom, as keywords or as 12 values in the order of the fields. The
defaults are the values of [`CTSheppLoganIntensities`](@ref).

The intensities are added up: the value of a voxel is the sum over the ellipsoids that contain it. With values of type
`Bool`, the object is a mask, see [`SheppLoganMask`](@ref).

# Fields
- `skull`: Outer ellipsoid (default: 2.0)
- `brain`: Interior of the skull (default: -0.98)
- `right_big`, `left_big`: The two large tilted ellipsoids, at negative and positive x (default: -0.02)
- `top`: Large ellipsoid at positive y (default: 0.01)
- `middle_high`, `middle_low`: Small ellipsoids near the center (default: 0.01)
- `bottom_left`, `bottom_center`, `bottom_right`: Small ellipsoids at negative y (default: 0.01)
- `extra_1`, `extra_2`: Ellipsoids that only the 3D phantom has (default: 0.02 and -0.02). They do not reach the axial slice
  at position 0, which is the original 2D phantom.
"""
Base.@kwdef struct SheppLoganIntensities{T <: Number}
    skull::T = 2.0
    brain::T = -0.98
    right_big::T = -0.02
    left_big::T = -0.02
    top::T = 0.01
    middle_high::T = 0.01
    bottom_left::T = 0.01
    middle_low::T = 0.01
    bottom_center::T = 0.01
    bottom_right::T = 0.01
    extra_1::T = 0.02
    extra_2::T = -0.02
end

SheppLoganIntensities(values::Vararg{Number, 12}) = SheppLoganIntensities{common_type(values...)}(values...)

SheppLoganIntensities{Bool}(; kwargs...) = mask_from_keywords(SheppLoganIntensities{Bool}, values(kwargs))

"""
    CTSheppLoganIntensities()

[`SheppLoganIntensities`](@ref) with the original low-contrast values for CT.

The values of the first ten ellipsoids are from [1]. The last two ellipsoids are part of the 3D version in [2].

# References
[1] L. A. Shepp and B. F. Logan, “The Fourier reconstruction of a head section,” IEEE Trans. Nucl. Sci., vol. 21, no. 3, pp. 21–43, Jun. 1974, doi: 10.1109/TNS.1974.6499235.

[2] C. Jacobson, “Fourier Methods in 3D-Reconstruction from Cone-Beam Data,” PhD Thesis, Linköping University, Linköping, Sweden, 1996.
"""
CTSheppLoganIntensities() = SheppLoganIntensities()

"""
    MRISheppLoganIntensities()

[`SheppLoganIntensities`](@ref) with the high-contrast values of Toft, which are common in MRI.

The values of the first ten ellipsoids are from [1]. The values of `extra_1` and `extra_2` (0.1 and -0.1), which the 2D
phantom of Toft does not have, are chosen by this package to have a similar contrast.

# References
[1] P. A. Toft, “The Radon Transform - Theory and Implementation,” PhD Thesis, Technical University of Denmark, Kgs. Lyngby, Denmark, 1996. [Online]. Available: https://orbit.dtu.dk/files/5529668/Binder1.pdf
"""
function MRISheppLoganIntensities()
    return SheppLoganIntensities(
        skull = 1.0, brain = -0.8, right_big = -0.2, left_big = -0.2, top = 0.1,
        middle_high = 0.1, bottom_left = 0.1, middle_low = 0.1, bottom_center = 0.1, bottom_right = 0.1,
        extra_1 = 0.1, extra_2 = -0.1 # Extended with similar contrast for 3D
    )
end

"""
    SheppLoganMask(; kwargs...)

Select ellipsoids of the Shepp-Logan phantom, with the names of the fields of [`SheppLoganIntensities`](@ref) as keywords.
No ellipsoid is selected by default. With the result in place of the intensities,
[`create_shepp_logan_phantom`](@ref) returns a mask.

Where ellipsoids overlap, the one listed last in the fields determines the mask. An ellipsoid that is not selected thus
leaves a hole in the ones before it: `skull = true` alone selects only the shell around the brain.

# Example
```julia
shell = create_shepp_logan_phantom(128, 128, 128; intensities = SheppLoganMask(skull = true))
large = create_shepp_logan_phantom(128, 128, 128; intensities = SheppLoganMask(right_big = true, left_big = true))
```
"""
function SheppLoganMask(; kwargs...)
    return SheppLoganIntensities{Bool}(; kwargs...)
end

"""
Helper function to get intensity.
"""
@inline function get_intensity(ti::SheppLoganIntensities, field::Symbol)
    return AdditiveIntensityValue(getfield(ti, field))
end

@inline function get_intensity(ti::SheppLoganIntensities{Bool}, field::Symbol)
    return MaskingIntensityValue(getfield(ti, field))
end
