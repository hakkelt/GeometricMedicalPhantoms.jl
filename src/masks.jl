# Intensities of type `Bool` select parts of a phantom, and the phantom is then a `BitArray`.
const PhantomMask = Union{
    TorsoIntensities{Bool}, SheppLoganIntensities{Bool}, TubesIntensities{Bool}, AbstractVector{TubesIntensities{Bool}},
}

has_mask(ti) = ti isa PhantomMask
has_mask(tis::AbstractVector) = any(has_mask, tis)

intensity_values(ti::Union{TorsoIntensities, SheppLoganIntensities}) = ntuple(i -> getfield(ti, i), Val(fieldcount(typeof(ti))))

# Element type of the array to draw into. Threads cannot write to the same word of a `BitArray`.
phantom_eltype(::PhantomMask, ::Type{T}) where {T} = Bool
phantom_eltype(_, ::Type{T}) where {T} = T

to_bitarray_if_mask(phantom, ::PhantomMask) = BitArray(phantom)
to_bitarray_if_mask(phantom, _) = phantom
