"""
    SpinMotion(dx, dy, dz, t, t_unit)

One component of the motion of a [`SpinPhantom`](@ref).

# Fields
- `dx`, `dy`, `dz`: Displacements in meters, one row per spin and one column per motion state. The
  states are spread evenly over `[0, 1]`.
- `t`: Time points in seconds
- `t_unit`: Motion state in `[0, 1]` at each time point

An `ArgumentError` is thrown if the sizes of the displacements, or the lengths of `t` and `t_unit`, differ.
"""
struct SpinMotion{T <: AbstractFloat}
    dx::Matrix{T}
    dy::Matrix{T}
    dz::Matrix{T}
    t::Vector{T}
    t_unit::Vector{T}
    function SpinMotion{T}(dx, dy, dz, t, t_unit) where {T <: AbstractFloat}
        Base.require_one_based_indexing(dx, dy, dz, t, t_unit)
        size(dx) == size(dy) == size(dz) || throw(ArgumentError("dx, dy and dz must have the same size"))
        length(t) == length(t_unit) || throw(ArgumentError("t and t_unit must have the same length"))
        return new{T}(dx, dy, dz, t, t_unit)
    end
end

SpinMotion(dx::AbstractMatrix{T}, dy, dz, t, t_unit) where {T <: AbstractFloat} = SpinMotion{T}(dx, dy, dz, t, t_unit)

function Base.show(io::IO, motion::SpinMotion{T}) where {T}
    nspins, nstates = size(motion.dx)
    return print(io, "SpinMotion{", T, "}(", nspins, " spins, ", nstates, " states, ", length(motion.t), " time points)")
end

"""
    SpinPhantom(x, y, z, tissue, tissue_names, motion)

Phantom described by spins instead of voxels: a position and a tissue for every spin, and the
trajectories the spins follow. Created by [`torso_spins`](@ref), [`shepp_logan_spins`](@ref) and
[`tubes_spins`](@ref), and converted to a KomaMRI phantom by [`koma_phantom`](@ref).

# Fields
- `x`, `y`, `z`: Reference positions in meters
- `tissue`: Index of the tissue of each spin in `tissue_names`, starting from 1
- `tissue_names::Vector{Symbol}`: Tissues of the phantom
- `motion::Vector{SpinMotion{T}}`: Motion components, whose displacements add up; empty for a static
  phantom

`length` returns the number of spins. An `ArgumentError` is thrown if the number of positions, tissue indices or
displacements differs from the number of spins.
"""
struct SpinPhantom{T <: AbstractFloat}
    x::Vector{T}
    y::Vector{T}
    z::Vector{T}
    tissue::Vector{Int32}
    tissue_names::Vector{Symbol}
    motion::Vector{SpinMotion{T}}
    function SpinPhantom{T}(x, y, z, tissue, tissue_names, motion) where {T <: AbstractFloat}
        Base.require_one_based_indexing(x, y, z, tissue, tissue_names, motion)
        length(x) == length(y) == length(z) == length(tissue) ||
            throw(ArgumentError("x, y, z and tissue must have one element for every spin"))
        all(in(eachindex(tissue_names)), tissue) || throw(ArgumentError("tissue must hold indices of tissue_names"))
        all(m -> size(m.dx, 1) == length(x), motion) ||
            throw(ArgumentError("the displacements of the motion must have one row for every spin"))
        return new{T}(x, y, z, tissue, tissue_names, motion)
    end
end

SpinPhantom(x::AbstractVector{T}, y, z, tissue, tissue_names, motion) where {T <: AbstractFloat} =
    SpinPhantom{T}(x, y, z, tissue, tissue_names, motion)

Base.length(spins::SpinPhantom) = length(spins.x)

function Base.show(io::IO, spins::SpinPhantom{T}) where {T}
    return print(io, "SpinPhantom{", T, "}(", length(spins), " spins, ", length(spins.tissue_names), " tissues, ", length(spins.motion), " motion components)")
end

"""
    koma_phantom(spins::SpinPhantom, props; B0=nothing, name="phantom") -> KomaMRIBase.Phantom

Convert a [`SpinPhantom`](@ref) to a KomaMRI `Phantom`. Available after loading `KomaMRI` or
`KomaMRIBase`.

# Arguments
- `spins`: Spins created by [`torso_spins`](@ref), [`shepp_logan_spins`](@ref) or [`tubes_spins`](@ref)
- `props`: Matching [`TorsoTissueProperties`](@ref), [`SheppLoganTissueProperties`](@ref) or
  [`TubesTissueProperties`](@ref)

# Keywords
- `B0`: Field strength in tesla. Required only when a tissue has a nonzero `shift_ppm`, which it
  converts to an off-resonance frequency.
- `name`: Name of the KomaMRI phantom

Positions and motion do not depend on the tissue properties, so one `SpinPhantom` can be converted
repeatedly with different `props`. Spins of tissues with a proton density of zero are left out. The
proton density of a spin is constant in KomaMRI: where the motion compresses or expands a tissue, its
signal per volume changes.

An `ArgumentError` is thrown if `props` does not describe the tissues of `spins`, for example because the number of tubes
differs, or if no spin has a proton density above zero.

# Example
```julia
using GeometricMedicalPhantoms, KomaMRIBase

spins = tubes_spins(64, 64, 16; n_tubes = 2)
water = TissueProperties(ρ = 1.0, T1 = 3.0, T2 = 2.0)
gel = TissueProperties(ρ = 0.9, T1 = 0.8, T2 = 0.06)
plastic = TissueProperties(ρ = 0.0, T1 = 1.0, T2 = 1.0)
props = TubesTissueProperties(outer_cylinder = water, tube_wall = plastic, tube_fillings = [gel, water])
obj = koma_phantom(spins, props)
```
"""
function koma_phantom end

function koma_phantom_hint(io::IO, exc, argtypes, kwargs)
    if exc.f === koma_phantom && isnothing(Base.get_extension(@__MODULE__, :GeometricMedicalPhantomsKomaMRIBaseExt))
        print(io, "\n`koma_phantom` requires KomaMRI: run `using KomaMRI` or `using KomaMRIBase` first.")
    end
    return nothing
end

const CM_PER_M = 100

# Grid of candidate spins in cm: the voxel centers of a phantom, moved to `center`
spin_axis(n::Int, fov::Real, center::Real) = collect(Float64, voxel_axis(n, fov, 0.0) .+ center)

function spin_axes(ns::NTuple{3, Int}, fov, center)
    fov_cm = check_grid(ns, fov)
    length(center) == 3 && all(isfinite, center) || throw(ArgumentError("center must have 3 finite elements"))
    return map(spin_axis, ns, fov_cm, NTuple{3, Float64}(center))
end

"""
Geometry of a shape needed to follow its motion: centre and radii, in the normalized coordinates of
the phantom.
"""
struct ShapePose
    center::NTuple{3, Float64}
    radii::NTuple{3, Float64}
end
ShapePose(s::Union{Ellipsoid, SuperEllipsoid}) = ShapePose((s.cx, s.cy, s.cz), (s.rx, s.ry, s.rz))

"""
Drawing context that records the pose of every shape in drawing order.
"""
struct PoseContext
    poses::Vector{ShapePose}
end

function draw_shape!(ctx::PoseContext, shape::Shape)
    push!(ctx.poses, ShapePose(shape))
    return nothing
end

"""
Drawing context that writes the drawing index of the topmost shape into `owner` (0 where there is no
shape) and records the tissue of every shape, which the shapes carry as their intensity.
"""
struct OwnerContext
    canvas::DrawContext3D{Array{Int32, 3}, Vector{Float64}, Vector{Float64}, Vector{Float64}}
    tissue::Vector{Int32}
end

tissue_index(intensity::Real) = Int32(intensity)
tissue_index(intensity::Union{AdditiveIntensityValue, MaskingIntensityValue}) = Int32(intensity.value)

with_intensity(s::Ellipsoid, v) = Ellipsoid(s.cx, s.cy, s.cz, s.rx, s.ry, s.rz, v)
with_intensity(s::SuperEllipsoid, v) = SuperEllipsoid(s.cx, s.cy, s.cz, s.rx, s.ry, s.rz, s.ex, v)
with_intensity(s::RotatedEllipsoid{T}, v) where {T} =
    RotatedEllipsoid{T, typeof(v)}(s.cx, s.cy, s.cz, s.rx, s.ry, s.rz, s.phi, s.theta, s.psi, v, s.axis_order)
with_intensity(s::CylinderZ, v) = CylinderZ(s.cx, s.cy, s.cz, s.r, s.height, v)

function draw_shape!(ctx::OwnerContext, shape::Shape)
    push!(ctx.tissue, tissue_index(shape.intensity))
    draw_shape!(ctx.canvas, with_intensity(shape, MaskingIntensityValue(Int32(length(ctx.tissue)))))
    return nothing
end

"""
Draw a phantom with `draw!(ctx)` on the axes `axes_cm ./ scale_cm`. Returns the topmost shape of every
voxel and the tissue of every shape.
"""
function shape_owners(draw!::F, axes_cm::NTuple{3, Vector{Float64}}, scale_cm::Real) where {F}
    owner = zeros(Int32, map(length, axes_cm))
    ax, ay, az = map(ax -> ax ./ scale_cm, axes_cm)
    ctx = OwnerContext(DrawContext3D(owner, ax, ay, az), Int32[])
    draw!(ctx)
    return owner, ctx.tissue
end

function spin_phantom(
        ::Type{T}, owner::Array{Int32, 3}, shape_tissue::Vector{Int32}, axes_cm, names::Vector{Symbol},
        motion::Vector{SpinMotion{T}} = SpinMotion{T}[]
    ) where {T}
    voxels = findall(!iszero, owner)
    x, y, z = ntuple(d -> T[axes_cm[d][I[d]] / CM_PER_M for I in voxels], Val(3))
    return SpinPhantom{T}(x, y, z, Int32[shape_tissue[owner[I]] for I in voxels], names, motion)
end
