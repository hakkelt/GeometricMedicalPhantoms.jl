# Intensities of type `Bool` select parts of a phantom, and the phantom is then a `BitArray`.
const PhantomMask = Union{
    TorsoIntensities{Bool}, SheppLoganIntensities{Bool}, TubesIntensities{Bool}, AbstractVector{TubesIntensities{Bool}},
}

has_mask(ti) = ti isa PhantomMask
has_mask(tis::AbstractVector) = any(has_mask, tis)

intensity_values(ti::Union{TorsoIntensities, SheppLoganIntensities}) = ntuple(i -> getfield(ti, i), Val(fieldcount(typeof(ti))))
intensity_values(ti::TubesIntensities) = Iterators.flatten(((ti.outer_cylinder, ti.tube_wall), ti.tube_fillings))

# Checks that the phantom can have the element type `T` with these intensities.
function check_intensities(intensities, supersample::Integer, ::Type{T}) where {T}
    check_supersample_eltype(supersample, has_mask(intensities), T)
    check_eltype(intensity_values(intensities), T)
    return nothing
end

function check_intensities(intensities::AbstractVector, supersample::Integer, ::Type{T}) where {T}
    isempty(intensities) && throw(ArgumentError("the vector of intensities is empty"))
    check_supersample_eltype(supersample, has_mask(intensities), T)
    foreach(frame -> check_eltype(intensity_values(frame), T), intensities)
    return nothing
end

# Element type of the array to draw into. Threads cannot write to the same word of a `BitArray`.
phantom_eltype(::PhantomMask, ::Type{T}) where {T} = Bool
phantom_eltype(_, ::Type{T}) where {T} = T

to_bitarray_if_mask(phantom, ::PhantomMask) = BitArray(phantom)
to_bitarray_if_mask(phantom, _) = phantom
