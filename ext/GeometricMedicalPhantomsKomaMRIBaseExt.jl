module GeometricMedicalPhantomsKomaMRIBaseExt

using GeometricMedicalPhantoms: GeometricMedicalPhantoms, AbstractTissueProperties, SpinMotion, SpinPhantom, tissue_list, tissue_names
using KomaMRIBase: AllSpins, Motion, MotionList, Path, Phantom, TimeCurve, γ

const PPM = 1.0e-6

function GeometricMedicalPhantoms.koma_phantom(spins::SpinPhantom{T}, props::AbstractTissueProperties; B0::Union{Nothing, Real} = nothing, name::AbstractString = "phantom") where {T}
    names = tissue_names(props)
    names == spins.tissue_names || throw(
        ArgumentError("the tissue properties do not match the spins: $(typeof(props)) describes $(join(names, ", ")), the spins have $(join(spins.tissue_names, ", "))")
    )
    tissues = tissue_list(props)
    if isnothing(B0) && any(p -> p.ρ > 0 && p.shift_ppm != 0, tissues)
        throw(ArgumentError("`B0` is required to convert a nonzero `shift_ppm` to an off-resonance frequency"))
    end
    field = isnothing(B0) ? 0.0 : Float64(B0)
    keep = findall(k -> tissues[k].ρ > 0, spins.tissue)
    isempty(keep) && throw(ArgumentError("the phantom has no spins with a nonzero proton density"))
    kept_tissue = spins.tissue[keep]
    values(property::F) where {F} = T[property(tissues[k]) for k in kept_tissue]
    return Phantom(;
        name = String(name),
        x = spins.x[keep], y = spins.y[keep], z = spins.z[keep],
        ρ = values(p -> p.ρ), T1 = values(p -> p.T1), T2 = values(p -> p.T2), T2s = values(p -> p.T2s),
        Δw = values(p -> 2π * γ * field * p.shift_ppm * PPM),
        motion = MotionList((koma_motion(m, keep) for m in spins.motion)...),
    )
end

# Every motion covers all spins: KomaMRI cannot simulate on several threads when a thread gets only
# spins without motion (JuliaHealth/KomaMRI.jl#980).
function koma_motion(m::SpinMotion, keep::Vector{Int})
    # The components of the blood inflow are the same array, which can be large.
    dx = m.dx[keep, :]
    dy = m.dy === m.dx ? dx : m.dy[keep, :]
    dz = m.dz === m.dx ? dx : m.dz[keep, :]
    return Motion(Path(dx, dy, dz), TimeCurve(; t = m.t, t_unit = m.t_unit), AllSpins())
end

end
