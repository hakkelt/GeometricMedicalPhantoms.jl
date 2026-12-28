# Largest change of a displacement in the last sweep, relative to the smallest distance between voxels
const DISPLACEMENT_TOLERANCE = 1.0e-4
const MAX_SWEEPS = 5000
# Factor of successive over-relaxation, between 1 (Gauss-Seidel) and 2 (unstable). Values close to 2 suit
# large grids.
const OVER_RELAXATION = 1.8
# Several chunks per thread balance the load.
const CHUNKS_PER_THREAD = 4

# Every point of a shape moves with the affine map that takes the reference pose of the shape to its
# current pose.
@inline function shape_displacement(from::ShapePose, to::ShapePose, p::NTuple{3, Float64})
    return ntuple(Val(3)) do d
        to.center[d] - p[d] + to.radii[d] / from.radii[d] * (p[d] - from.center[d])
    end
end

"""
Displacement field solver on the voxels covered by the reference shapes.

Later shapes are painted over earlier ones, so the interface between two tissues is the surface of
the shape with the higher drawing index. Voxels next to an interface move with that shape
(`driver`), and the voxels in between get a harmonic interpolation of their motion. Following each
voxel's own shape instead would open gaps and overlaps where shapes slide over each other.
"""
struct DisplacementSolver
    points::Vector{NTuple{3, Float64}}   # normalized coordinates of the covered voxels
    driver::Vector{Int32}                # shape that moves the voxel, or its own shape if it is free
    neighbors::Matrix{Int32}             # 6 face neighbors of each voxel, 0 if not covered
    weights::NTuple{6, Float64}
    free::NTuple{2, Vector{Int32}}       # interpolated voxels, split by checkerboard color
    tolerance::Float64
end

function DisplacementSolver(
        owner::Array{Int32, 3}, shape_tissue::Vector{Int32}, axes_cm, fov, scale_cm::Real
    )
    voxels = findall(!iszero, owner)
    number = zeros(Int32, size(owner))
    for (n, I) in pairs(voxels)
        number[I] = n
    end
    points = [ntuple(d -> axes_cm[d][I[d]] / scale_cm, Val(3)) for I in voxels]
    steps = (
        CartesianIndex(-1, 0, 0), CartesianIndex(1, 0, 0), CartesianIndex(0, -1, 0),
        CartesianIndex(0, 1, 0), CartesianIndex(0, 0, -1), CartesianIndex(0, 0, 1),
    )
    neighbors = zeros(Int32, 6, length(voxels))
    driver = zeros(Int32, length(voxels))
    free = (Int32[], Int32[])
    for (n, I) in pairs(voxels)
        tissue = shape_tissue[owner[I]]
        top = owner[I]
        at_interface = false
        for (k, step) in pairs(steps)
            J = I + step
            checkbounds(Bool, owner, J) || continue
            neighbors[k, n] = number[J]
            other = owner[J]
            if other == 0 || shape_tissue[other] != tissue
                at_interface = true
                top = max(top, other)
            end
        end
        driver[n] = at_interface ? top : owner[I]
        at_interface || push!(free[1 + isodd(sum(Tuple(I)))], n)
    end
    spacing = ntuple(d -> fov[d] / size(owner, d) / scale_cm, Val(3))
    # Weights of the 7-point Laplacian, relative to the finest direction. Neighbors 2d - 1 and 2d are along axis d.
    weights = ntuple(k -> (minimum(spacing) / spacing[(k + 1) ÷ 2])^2, Val(6))
    return DisplacementSolver(points, driver, neighbors, weights, free, DISPLACEMENT_TOLERANCE * minimum(spacing))
end

"""
Overwrite the 3 x N matrix `u` with the displacements that take the shapes from the poses `from` to
the poses `to`. If `warm_start`, the values of `u` at the free voxels are the initial guess.
"""
function solve_displacement!(u::Matrix{Float64}, solver::DisplacementSolver, from::Vector{ShapePose}, to::Vector{ShapePose}; warm_start::Bool, max_sweeps::Int = MAX_SWEEPS)
    is_free = falses(length(solver.points))
    foreach(color -> is_free[color] .= true, solver.free)
    for n in eachindex(solver.points)
        warm_start && is_free[n] && continue
        shape = solver.driver[n]
        v = shape_displacement(from[shape], to[shape], solver.points[n])
        for d in 1:3
            u[d, n] = v[d]
        end
    end
    changes = zeros(CHUNKS_PER_THREAD * Threads.nthreads())
    for _ in 1:max_sweeps
        change = max(relax_color!(u, solver, solver.free[1], changes), relax_color!(u, solver, solver.free[2], changes))
        change <= solver.tolerance && return u
    end
    @warn "The torso displacement field did not converge in $max_sweeps sweeps"
    return u
end

# The neighbors of a voxel have the opposite color, so the voxels of one color update independently.
function relax_color!(u::Matrix{Float64}, solver::DisplacementSolver, color::Vector{Int32}, changes::Vector{Float64})
    nchunks = length(changes)
    @batch for c in 1:nchunks
        first = (c - 1) * length(color) ÷ nchunks + 1
        last = c * length(color) ÷ nchunks
        changes[c] = relax_range!(u, solver.neighbors, solver.weights, color, first:last)
    end
    return maximum(changes)
end

# Polyester passes arrays as pointer-backed wrappers, so the arguments cannot be restricted to `Array`.
function relax_range!(
        u::AbstractMatrix, neighbors::AbstractMatrix, weights::NTuple{6, Float64},
        color::AbstractVector, range::UnitRange{Int}
    )
    largest = 0.0
    for i in range
        n = color[i]
        s1 = s2 = s3 = total = 0.0
        for k in 1:6
            m = neighbors[k, n]
            m == 0 && continue
            w = weights[k]
            s1 += w * u[1, m]
            s2 += w * u[2, m]
            s3 += w * u[3, m]
            total += w
        end
        total == 0 && continue
        δ1 = OVER_RELAXATION * (s1 / total - u[1, n])
        δ2 = OVER_RELAXATION * (s2 / total - u[2, n])
        δ3 = OVER_RELAXATION * (s3 / total - u[3, n])
        u[1, n] += δ1
        u[2, n] += δ2
        u[3, n] += δ3
        largest = max(largest, abs(δ1), abs(δ2), abs(δ3))
    end
    return largest
end
