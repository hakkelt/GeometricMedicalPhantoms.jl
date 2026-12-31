"""
    shepp_logan_spins(nx::Int, ny::Int, nz::Int; fov=(20, 20, 20), center=(0, 0, 0), eltype=Float32) -> SpinPhantom

Place one spin at the center of every voxel inside the 3D Shepp-Logan phantom. The intensities of
[`create_shepp_logan_phantom`](@ref) add up where ellipsoids overlap; here a spin belongs to the last
drawn ellipsoid that contains it. Voxels outside the phantom have no spins.

# Keywords
- `fov`: Size of the spin grid in cm
- `center`: Center of the spin grid in cm
- `eltype`: Floating-point type of the positions
"""
function shepp_logan_spins(nx::Int, ny::Int, nz::Int; fov = (20, 20, 20), center = (0, 0, 0), eltype::Type{T} = Float32) where {T <: AbstractFloat}
    axes_cm = spin_axes((nx, ny, nz), fov, center)
    owner, tissue = shape_owners(axes_cm, SHEPP_LOGAN_SCALE_CM) do ctx
        # The intensity of each tissue is its index.
        draw_shepp_logan_shapes!(ctx, SheppLoganIntensities((1.0:fieldcount(SheppLoganIntensities))...))
    end
    return spin_phantom(T, owner, tissue, axes_cm, tissue_names(SheppLoganTissueProperties))
end

"""
    tubes_spins(nx::Int, ny::Int, nz::Int; n_tubes=6, geometry=TubesGeometry(), fov=(10, 10, 10), center=(0, 0, 0), eltype=Float32) -> SpinPhantom

Place one spin at the center of every voxel inside the tubes phantom. The other voxels have no spins.

# Keywords
- `n_tubes`: Number of tubes, which must match the number of `tube_fillings` in the [`TubesTissueProperties`](@ref)
- `geometry::TubesGeometry`: Size of the cylinder and the tubes
- `fov`: Size of the spin grid in cm
- `center`: Center of the spin grid in cm
- `eltype`: Floating-point type of the positions
"""
function tubes_spins(
        nx::Int, ny::Int, nz::Int; n_tubes::Integer = 6, geometry::TubesGeometry = TubesGeometry(),
        fov = (10, 10, 10), center = (0, 0, 0), eltype::Type{T} = Float32
    ) where {T <: AbstractFloat}
    n_tubes >= 1 || throw(ArgumentError("n_tubes must be at least 1, got $n_tubes"))
    axes_cm = spin_axes((nx, ny, nz), fov, center)
    # The intensity of each tissue is its index.
    ids = TubesIntensities(outer_cylinder = 1.0, tube_wall = 2.0, tube_fillings = collect(3.0:(n_tubes + 2)))
    owner, tissue = shape_owners(axes_cm, TUBES_SCALE_CM) do ctx
        draw_tubes_shapes!(ctx, geometry, ids)
    end
    return spin_phantom(T, owner, tissue, axes_cm, tissue_names(TubesTissueProperties, n_tubes))
end
