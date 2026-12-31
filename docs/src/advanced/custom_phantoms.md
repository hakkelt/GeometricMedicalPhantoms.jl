# Building Custom Phantoms

This guide shows how to create new phantom types from scratch using the geometric primitives provided by GeometricMedicalPhantoms. We'll walk through the key concepts and build a complete example.

## Overview: From Primitives to Phantoms

Every phantom in GeometricMedicalPhantoms follows the same pattern:

1. **Define geometry parameters**: Create a struct to parameters of your phantom geometry (e.g., centers, radii, etc.) -- Optional
2. **Define intensities**: Create a struct specifying how to assign intensities to tissues
3. **Define drawing function**: Write a `draw_*!(ctx, geometry, intensities)` function that calls `draw_shape!(ctx, shape)` for each primitive — shapes are drawn directly onto the context rather than collected in an intermediate array
4. **Render**: Construct a `DrawContext3D` or `DrawContext2D` and call your drawing function, then return the image

## Intensity Assignment: Additive vs. Masking

When primitives overlap, their intensities combine according to one of two modes:

### Additive Mode

The intensity of a primitive is added to the voxels that it covers. A voxel that several primitives cover holds the sum of their intensities. A primitive uses this mode if its intensity is an [`AdditiveIntensityValue`](@ref GeometricMedicalPhantoms.AdditiveIntensityValue).

**Use when**: The intensities are defined as differences from the surrounding structure, as in the Shepp-Logan phantom.

### Masking Mode

Later primitives overwrite earlier ones, so the order matters. A primitive uses this mode if its intensity is a plain number or a [`MaskingIntensityValue`](@ref GeometricMedicalPhantoms.MaskingIntensityValue).

**Use when**: Inner structures replace the outer ones, such as the heart chambers inside the torso.

## Combining Primitives

```@setup custom_setup
using GeometricMedicalPhantoms
using MIRTjim: jim
using Plots
```

The example draws a cylinder inside an ellipsoid in both modes:

```@example custom_setup
using GeometricMedicalPhantoms: AdditiveIntensityValue

ax = range(-1, 1, length = 128)
masking, additive = zeros(Float32, 128, 128), zeros(Float32, 128, 128)

# Slices at z = 0. The arguments of the shapes are the center, the radii (or radius and height), and the intensity.
draw!(masking, ax, ax, 0.0, Ellipsoid(0, 0, 0, 0.7, 0.6, 0.5, 0.5))
draw!(masking, ax, ax, 0.0, CylinderZ(0, 0, 0, 0.2, 1.5, 0.9))

draw!(additive, ax, ax, 0.0, Ellipsoid(0, 0, 0, 0.7, 0.6, 0.5, AdditiveIntensityValue(0.5)))
draw!(additive, ax, ax, 0.0, CylinderZ(0, 0, 0, 0.2, 1.5, AdditiveIntensityValue(0.9)))

println("Center: $(masking[64, 64]) with masking, $(additive[64, 64]) with adding")
nothing # hide
```

## Example: Building a Simple Brain Phantom

Let's create a minimal custom phantom showing a brain with ventricles and a tumor. This example follows the pattern used in the package's built-in phantoms.

```@setup custom_setup
using GeometricMedicalPhantoms
using MIRTjim: jim
using Plots
```

### Step 1: Define Geometry Structure

First, define the geometry parameters and a function that generates the shapes:

```@example custom_setup
# Custom geometry structure for our brain phantom
struct SimpleBrainGeometry
    brain_radius::Float32      # Radius of brain ellipsoid
    ventricle_radius::Float32  # Central ventricles
    tumor_radius::Float32      # Lesion/tumor size
    tumor_position::NTuple{3, Float32}  # (x, y, z) position
end

# Default constructor
SimpleBrainGeometry() = SimpleBrainGeometry(0.8f0, 0.15f0, 0.1f0, (0.3f0, 0.2f0, 0.0f0))

# Function that draws all shapes directly onto a rendering context
function draw_brain_shapes!(ctx, geom::SimpleBrainGeometry, intensities)
    # Brain ellipsoid (outermost)
    GeometricMedicalPhantoms.draw_shape!(ctx, Ellipsoid(
        0.0f0, 0.0f0, 0.0f0,  # center
        geom.brain_radius, geom.brain_radius * 1.1f0, geom.brain_radius * 0.9f0,  # radii
        intensities.brain
    ))
    
    # Ventricles (overwrites brain interior)
    GeometricMedicalPhantoms.draw_shape!(ctx, Ellipsoid(
        0.0f0, 0.0f0, 0.0f0,
        geom.ventricle_radius, geom.ventricle_radius * 1.5f0, geom.ventricle_radius * 2f0,
        intensities.ventricles
    ))
    
    # Tumor (overwrites everything at its location)
    tx, ty, tz = geom.tumor_position
    GeometricMedicalPhantoms.draw_shape!(ctx, Ellipsoid(
        tx, ty, tz,
        geom.tumor_radius * 1.2f0, geom.tumor_radius * 1.0f0, geom.tumor_radius * 0.8f0,
        intensities.tumor
    ))
    return nothing
end
nothing # hide
```

### Step 2: Define Intensity Structure

This struct holds the intensities. With `Bool` values, it is a mask:

```@example custom_setup
struct SimpleBrainIntensities{T}
    brain::T
    ventricles::T
    tumor::T
end

SimpleBrainIntensities() = SimpleBrainIntensities(0.6f0, 0.9f0, 1.0f0)

# Selects the given parts
SimpleBrainMask(; brain = false, ventricles = false, tumor = false) = SimpleBrainIntensities(brain, ventricles, tumor)
nothing # hide
```

### Step 3: Create Rendering Function

Now create the main function that ties everything together:

```@example custom_setup
# Coordinates of the centers of `n` voxels that cover the length `fov`
voxel_centers(fov, n) = ((1:n) .- (n + 1) / 2) .* (fov / n)

function create_simple_brain_phantom(
    nx::Int, ny::Int, nz::Int;
    fov::NTuple{3, Float32} = (2.0f0, 2.0f0, 2.0f0),
    geometry::SimpleBrainGeometry = SimpleBrainGeometry(),
    intensities = SimpleBrainIntensities(),
    eltype::Type = Float32
)
    # Initialize phantom array
    phantom = zeros(eltype, nx, ny, nz)
    
    # Coordinates of the voxel centers
    ax_x, ax_y, ax_z = map(voxel_centers, fov, (nx, ny, nz))
    
    # Create drawing context and draw all shapes onto the phantom
    ctx = GeometricMedicalPhantoms.DrawContext3D(phantom, ax_x, ax_y, ax_z)
    draw_brain_shapes!(ctx, geometry, intensities)
    
    return phantom
end

# Create the phantom
brain_phantom = create_simple_brain_phantom(128, 128, 128)
println("Brain phantom created with size: $(size(brain_phantom))")
nothing # hide
```

### Step 4: Visualize Your Custom Result

```@example custom_setup
# Extract center slices for all three planes
axial_slice = brain_phantom[:, :, div(128, 2)]
coronal_slice = brain_phantom[:, div(128, 2), :]
sagittal_slice = brain_phantom[div(128, 2), :, :]

# Create a single row plot with three images
fig = plot(layout=(1, 3), size=(1200, 400))
heatmap!(fig[1], axial_slice', title="Axial", aspect_ratio=:equal, color=:grays, legend=false, axis=false)
heatmap!(fig[2], coronal_slice', title="Coronal", aspect_ratio=:equal, color=:grays, legend=false, axis=false)
heatmap!(fig[3], sagittal_slice', title="Sagittal", aspect_ratio=:equal, color=:grays, legend=false, axis=false)

savefig(fig, "custom_brain_views.png"); nothing # hide
```

![custom_brain_views.png](custom_brain_views.png)

You can also create masks to extract specific structures:

```@example custom_setup
# Create a mask showing only the tumor
tumor_mask = create_simple_brain_phantom(
    128, 128, 128; 
    intensities=SimpleBrainMask(tumor=true),
    eltype=Bool
)

jim(tumor_mask[:, :, div(128, 2)]; title="Tumor Mask")
savefig("custom_brain_tumor_mask.png"); nothing # hide
```

![custom_brain_tumor_mask.png](custom_brain_tumor_mask.png)


## Key Design Principles

When building custom phantoms, follow these practices:

### 1. Separate Concerns
- **Geometry parameters**: Define a struct to hold all shape parameters (radii, centers, etc.)
- **Intensity structure**: Holds tissue properties (signal values or boolean masks)
- **Drawing function**: `draw_*!(ctx, geometry, intensities)` draws shapes directly onto the context — no intermediate shape arrays
- **Rendering function**: Creates axes, allocates the phantom, builds the `DrawContext`, calls the drawing function, and returns the result

### 2. Coordinate System
Define shapes in physical units (cm), not voxel indices, so that the phantom does not depend on the resolution. The axes hold the coordinates of the voxel centers, which are half a voxel away from the edges of the field of view:

```julia
x_coords = ((1:nx) .- (nx + 1) / 2) .* (fov[1] / nx)
```

The axes must be evenly spaced and increasing. To flip an axis, reverse the image after drawing.

### 3. Rendering Order
In masking mode, render in order from:
1. Large outer structures
2. Medium interior structures
3. Small details/pathology last

This ensures later structures overwrite earlier ones correctly.

### 4. Documentation
Include docstrings explaining:
- Purpose of each parameter
- Typical values
- Biological meaning

Example:

```julia
"""
    create_custom_phantom(nx, ny, nz; fov=(20,20,20), geometry=..., intensities=...)

Create a custom phantom.

# Arguments
- `nx, ny, nz`: Grid dimensions
- `fov`: Field of view in cm (default: (20, 20, 20))
- `geometry`: Geometry structure with shape parameters
- `intensities`: Intensity structure with tissue values

# Returns
- `phantom::Array{Float32, 3}`: Generated phantom array
"""
```

### 5. Parameter Validation
Validate inputs to catch errors early:

```julia
function create_phantom(nx, ny, nz; ...)
    nx > 0 || throw(ArgumentError("nx must be positive"))
    ny > 0 || throw(ArgumentError("ny must be positive"))
    nz > 0 || throw(ArgumentError("nz must be positive"))
    # ... rest of function
end
```

## Integration into the Package

Once you've defined a custom phantom, you can integrate it with the package by:

1. Creating a module file in `src/`
2. Defining your geometry and intensity structures
3. Implementing a public `create_*_phantom` function
4. Adding tests to `test/`
5. Documenting in the guide (this page)

The package structure supports arbitrary custom phantoms while maintaining consistency with built-in phantoms.
