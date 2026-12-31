"""
    Shape

Supertype of the geometric shapes. A subtype needs a method of [`draw!`](@ref) for volumes, and one for
slices. Coronal and sagittal slices also need [`rotate_coronal`](@ref GeometricMedicalPhantoms.rotate_coronal)
and [`rotate_sagittal`](@ref GeometricMedicalPhantoms.rotate_sagittal).
"""
abstract type Shape end

"""
    AdditiveIntensityValue(value)

Intensity of a shape that is added to the voxels inside the shape.
"""
struct AdditiveIntensityValue{T}
    value::T
end

"""
    MaskingIntensityValue(value)

Intensity of a shape that replaces the voxels inside the shape. A plain number does the same.
"""
struct MaskingIntensityValue{T}
    value::T
end

"""
    draw!(phantom::AbstractArray{T, 3}, ax_x, ax_y, ax_z, shape)
    draw!(phantom::AbstractArray{T, 2}, ax_x, ax_y, z::Real, shape)

Draw `shape` into a volume, or its cross-section at the height `z` into an image. The vectors `ax_x`,
`ax_y` and `ax_z` hold the coordinates of the voxels along each dimension, in the units of the shape. An
`ArgumentError` is thrown if they are not evenly spaced and increasing. The indices of `phantom` can start at any
number, and each vector must have the same indices as its dimension of `phantom`. Parts of the shape outside the axes
are ignored.

The type of the intensity of the shape determines how it combines with the content of `phantom`: a number
or a [`MaskingIntensityValue`](@ref GeometricMedicalPhantoms.MaskingIntensityValue) replaces the voxels, an
[`AdditiveIntensityValue`](@ref GeometricMedicalPhantoms.AdditiveIntensityValue) is added to them.

# Example
```jldoctest
julia> using GeometricMedicalPhantoms

julia> ax = range(-1, 1, length = 5);

julia> image = zeros(5, 5);

julia> draw!(image, ax, ax, 0.0, Ellipsoid(0, 0, 0, 1, 0.5, 1, 2.0))

julia> image
5×5 Matrix{Float64}:
 0.0  0.0  2.0  0.0  0.0
 0.0  0.0  2.0  0.0  0.0
 0.0  2.0  2.0  2.0  0.0
 0.0  0.0  2.0  0.0  0.0
 0.0  0.0  2.0  0.0  0.0
```
"""
function draw! end

"""
    draw_pixel!(image, intensity, idx...)

Combine the `intensity` of a shape with the voxel of `image` at `idx`. See [`draw!`](@ref) for the types of
intensities.
"""
function draw_pixel! end

@inline function draw_pixel!(image, intensity::AdditiveIntensityValue, idx...)
    return image[idx...] += intensity.value
end

@inline function draw_pixel!(image, intensity::MaskingIntensityValue, idx...)
    return image[idx...] = intensity.value
end

@inline draw_pixel!(image, intensity::Number, idx...) = image[idx...] = intensity

function check_part_names(::Type{I}, names) where {I}
    for name in names
        name in fieldnames(I) || throw(ArgumentError("the phantom has no part `$name`; its parts are $(join(fieldnames(I), ", "))"))
    end
    return nothing
end

# An intensity struct of type `I` in which only the given fields are selected
function mask_from_keywords(::Type{I}, selected::NamedTuple) where {I}
    check_part_names(I, keys(selected))
    none = NamedTuple{fieldnames(I)}(ntuple(_ -> false, Val(fieldcount(I))))
    return I(merge(none, selected)...)
end

# Type to which all arguments can be promoted
common_type(args...) = promote_type(map(typeof, args)...)

"""
    idx_range(ax::AbstractVector, c::Real, r::Real) -> UnitRange{Int}

Range of the indices of the axis `ax` that covers the interval from `c - r` to `c + r`. The axis must be evenly
spaced and increasing. The range is empty if the interval is far outside the axis. It is rounded outwards, so it can
include points just outside the interval, also when the interval itself contains none. A [`draw!`](@ref) method uses it to visit only the voxels near the shape.
"""
@inline function idx_range(ax::AbstractVector, c::Real, r::Real)
    n = length(ax)
    step = n > 1 ? axis_spacing(ax) : 1.0
    # Positions along the axis, counted from 1
    i_min = floor(Int, 1 + ((c - r) - first(ax)) / step)
    i_max = ceil(Int, 1 + ((c + r) - first(ax)) / step)
    return (max(i_min, 1):min(i_max, n)) .+ (firstindex(ax) - 1)
end

# Indices of the points of the axis from `c - r` to `c + r`. `idx_range` can include points just outside.
@inline function idx_inside(ax::AbstractVector, c::Real, r::Real)
    is = idx_range(ax, c, r)
    inside(i) = abs(ax[i] - c) <= r
    first_inside, last_inside = findfirst(inside, is), findlast(inside, is)
    return isnothing(first_inside) || isnothing(last_inside) ? (1:0) : is[first_inside]:is[last_inside]
end

"""
    DrawContext3D(image, ax_x, ax_y, ax_z)

Volume to draw into with [`draw_shape!`](@ref GeometricMedicalPhantoms.draw_shape!), and the coordinates of its
voxels.
"""
struct DrawContext3D{I <: AbstractArray, AX <: AbstractVector, AY <: AbstractVector, AZ <: AbstractVector}
    image::I
    ax_x::AX
    ax_y::AY
    ax_z::AZ
end

"""
    DrawContext2D{A}(image, ax_1, ax_2, position)

Slice to draw into with [`draw_shape!`](@ref GeometricMedicalPhantoms.draw_shape!). The orientation `A` is
`:axial`, `:coronal` or `:sagittal`, for a slice at the given position on the z, y or x axis. The vectors `ax_1`
and `ax_2` hold the coordinates along the remaining axes, in the order x, y, z.
"""
struct DrawContext2D{A, I <: AbstractArray, A1 <: AbstractVector, A2 <: AbstractVector, T <: Real}
    image::I
    ax_1::A1
    ax_2::A2
    ax_3_val::T
    DrawContext2D{A}(image::I, ax_1::A1, ax_2::A2, ax_3_val::T) where {A, I, A1, A2, T} =
        new{A, I, A1, A2, T}(image, ax_1, ax_2, ax_3_val)
end

"""
    rotate_coronal(shape)

The shape with its axes (x, y, z) mapped to (x, z, y). An axial slice of the result is a coronal slice of `shape`.
"""
function rotate_coronal end

"""
    rotate_sagittal(shape)

The shape with its axes (x, y, z) mapped to (y, z, x). An axial slice of the result is a sagittal slice of
`shape`.
"""
function rotate_sagittal end

"""
    draw_shape!(ctx, shape::Shape)

Draw `shape` into the volume or slice of the context `ctx`, a
[`DrawContext3D`](@ref GeometricMedicalPhantoms.DrawContext3D) or
[`DrawContext2D`](@ref GeometricMedicalPhantoms.DrawContext2D). Code that draws a phantom with this function
renders volumes and slices of any orientation.
"""
function draw_shape! end

@inline function draw_shape!(ctx::DrawContext3D, shape::Shape)
    draw!(ctx.image, ctx.ax_x, ctx.ax_y, ctx.ax_z, shape)
    return nothing
end

@inline function draw_shape!(ctx::DrawContext2D{:axial}, shape::Shape)
    draw!(ctx.image, ctx.ax_1, ctx.ax_2, ctx.ax_3_val, shape)
    return nothing
end

@inline function draw_shape!(ctx::DrawContext2D{:coronal}, shape::Shape)
    rotated = rotate_coronal(shape)
    draw!(ctx.image, ctx.ax_1, ctx.ax_2, ctx.ax_3_val, rotated)
    return nothing
end

@inline function draw_shape!(ctx::DrawContext2D{:sagittal}, shape::Shape)
    rotated = rotate_sagittal(shape)
    draw!(ctx.image, ctx.ax_1, ctx.ax_2, ctx.ax_3_val, rotated)
    return nothing
end

# Voxel centres of an `n`-voxel axis of length `fov` around 0, moved by `offset` voxels
voxel_axis(n::Int, fov::Real, offset::Real) = (range(-(n - 1) / 2, (n - 1) / 2, length = n) .+ offset) .* (fov / n)

# Area sampling: the mean of `supersample^D` point-sampled renderings, each on the voxel grid
# shifted by a sub-voxel offset. `render(offset)` returns the phantom with every voxel centre
# moved by `offset[d]` voxels along dimension `d`; the offsets are the centres of a regular
# `supersample^D` grid inside the voxel.
function render_supersampled(render, supersample::Integer, ::Val{D}) where {D}
    supersample >= 1 || throw(ArgumentError("supersample must be a positive integer, got $supersample"))
    supersample == 1 && return render(ntuple(_ -> 0.0, Val(D)))
    shifts = ((k - (supersample + 1) / 2) / supersample for k in 1:supersample)
    offsets = Iterators.product(ntuple(_ -> shifts, Val(D))...)
    acc = render(first(offsets))
    return mean_rendering!(acc, render, Iterators.drop(offsets, 1), supersample^D)
end

# Separate function because the type of the first rendering can depend on run-time values.
function mean_rendering!(acc::A, render, offsets, n) where {A}
    for offset in offsets
        acc .+= render(offset)::A
    end
    acc ./= n
    return acc
end

function check_supersample_eltype(supersample::Integer, is_mask::Bool, ::Type{T}) where {T}
    supersample == 1 && return nothing
    is_mask && throw(ArgumentError("supersample > 1 averages intensities and does not apply to a mask phantom"))
    T <: Integer && throw(ArgumentError("supersample > 1 averages intensities and does not support the element type $T"))
    return nothing
end
