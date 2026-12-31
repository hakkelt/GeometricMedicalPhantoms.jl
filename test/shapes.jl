# Shapes for tests, included in the modules that need them
const GMP = GeometricMedicalPhantoms

# The intensity of each tissue is its index.
const TORSO_IDS = TorsoIntensities((1.0:11.0)...)

# Collects the shapes instead of drawing them.
struct ShapeList
    shapes::Vector{Any}
end
GMP.draw_shape!(ctx::ShapeList, shape::GMP.Shape) = (push!(ctx.shapes, shape); nothing)

# One shape of every type, with a different size along each axis where the type allows it
const SHAPES = (
    Ellipsoid(0.1, -0.15, 0.05, 0.4, 0.6, 0.8, 1.0),
    SuperEllipsoid(0.1, -0.15, 0.05, 0.4, 0.6, 0.8, (1.2, 2.5, 6.0), 1.0),
    RotatedEllipsoid(0.1, -0.15, 0.05, 0.4, 0.6, 0.8, 0.3, 0.5, 0.7, 1.0),
    CylinderX(0.1, -0.15, 0.05, 0.4, 1.1, 1.0),
    CylinderY(0.1, -0.15, 0.05, 0.4, 1.1, 1.0),
    CylinderZ(0.1, -0.15, 0.05, 0.4, 1.1, 1.0),
)
