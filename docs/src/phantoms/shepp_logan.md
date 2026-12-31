# Shepp-Logan Phantom

The Shepp-Logan phantom is the classic test phantom in medical imaging. First introduced by Shepp and Logan in 1974, it represents a simplified model of the human head using overlapping ellipses, making it ideal for testing image reconstruction algorithms and understanding imaging physics.

## History and Design Philosophy

The original 2D phantom (Shepp & Logan, 1974) was designed as a synthetic test image for CT reconstruction, composed of 10 ellipses with different attenuation coefficients [1]. A more detailed 3D version was proposed in 1980 by the same researchers, but it didn't become widely used [2]. In 1988, Kak and Slaney popularized its use in the context of filtered backprojection algorithms, and defined a 3D version using 10 ellipsoids [3]. It became the standard test case because:

- **Simplicity**: Easy to generate and understand
- **Reproducibility**: Well-defined mathematical structure enables precise comparisons

Toft (1996) increased the contrast between the ellipses to make them easier to see [4]. This variant is common in MRI. Also in 1996, Caroline Jacobson suggested adding two extra ellipsoids to the 3D version to better match the original 2D design [5].

GeometricMedicalPhantoms.jl implements Jacobson's version, but it differs from it by a **shift in z-axis** by 0.25. This adjustment makes the connection between the original 2D phantom and the 3D volume more intuitive by centering the axial slice that matches the 2D phantom.

### References
[1] L. A. Shepp and B. F. Logan, “The Fourier reconstruction of a head section,” IEEE Trans. Nucl. Sci., 1974.

[2] L. A. Shepp, “Computerized tomography and nuclear magnetic resonance,” 1980.

[3] A. C. Kak and M. Slaney, Principles of Computerized Tomographic Imaging. IEEE Press, 1988.

[4] P. A. Toft, “The Radon Transform - Theory and Implementation,” PhD Thesis, 1996.

[5] C. Jacobson, “Fourier Methods in 3D-Reconstruction from Cone-Beam Data,” PhD Thesis, Department of Electrical Engineering, Linköping University, Linköping, Sweden, 1996.

### Comparison with ImagePhantoms.jl

Both the original 2D and Jacobson's version of the 3D Shepp-Logan phantom are available in the ImagePhantoms.jl package. For higher precision, one might prefer ImagePhantoms.jl, which samples the analytical definition in Fourier or Radon space directly. GeometricMedicalPhantoms.jl, however, provides more flexibility over geometry and intensity customization, and is optimized for fast voxel-based rendering.

## Basic Usage

```@setup imports
using GeometricMedicalPhantoms
using MIRTjim: jim
using Plots
```

### 2D Slices

Generate a 2D Shepp-Logan phantom at any orientation:

```@example imports
# Create axial (horizontal) slice
phantom_axial = create_shepp_logan_phantom(256, 256, :axial)
jim(phantom_axial; title="Axial View", clim=(0.95, 1.05), yflip=false)
savefig("shepp_logan_axial.png"); nothing # hide
```

![shepp_logan_axial.png](shepp_logan_axial.png)

```@example imports
# Create coronal slice, seen from the front
phantom_coronal = create_shepp_logan_phantom(256, 256, :coronal)
jim(phantom_coronal; title="Coronal View", clim=(0.95, 1.05), yflip=false)
savefig("shepp_logan_coronal.png"); nothing # hide
```

![shepp_logan_coronal.png](shepp_logan_coronal.png)

```@example imports
# Create sagittal slice, seen from the side
phantom_sagittal = create_shepp_logan_phantom(256, 256, :sagittal)
jim(phantom_sagittal; title="Sagittal View", clim=(0.95, 1.05), yflip=false)
savefig("shepp_logan_sagittal.png"); nothing # hide
```

![shepp_logan_sagittal.png](shepp_logan_sagittal.png)

### 3D Volume

Generate a full 3D phantom:

```@example imports
phantom_3d = create_shepp_logan_phantom(128, 128, 128)
println("Phantom shape: $(size(phantom_3d))")
println("Min value: $(minimum(phantom_3d))")
println("Max value: $(maximum(phantom_3d))")
nothing # hide
```

Create spatial slicing GIF showing all slices through the volume:

```@example imports
using FileIO, ImageIO, ImageMagick

# Create axial slices GIF (loop through z-axis)
nx, ny, nz = size(phantom_3d)
frames_axial = zeros(UInt8, ny, nx, nz)

for i in 1:nz
    slice = reverse(phantom_3d[:, :, i]', dims=1) # the first dimension of the slice is horizontal
    frames_axial[:, :, i] = map(x -> UInt8(round((clamp(x, 0.95, 1.05) - 0.95) / 0.1 * 255)), slice)
end

save("shepp_logan_axial_slices.gif", frames_axial, fps=10)
nothing # hide
```

![shepp_logan_axial_slices.gif](shepp_logan_axial_slices.gif)

```@example imports
# Create coronal slices GIF (loop through y-axis)
frames_coronal = zeros(UInt8, nz, nx, ny)
for i in 1:ny
    slice = reverse(phantom_3d[:, i, :]', dims=1) # the first dimension of the slice is horizontal
    frames_coronal[:, :, i] = map(x -> UInt8(round((clamp(x, 0.95, 1.05) - 0.95) / 0.1 * 255)), slice)
end

save("shepp_logan_coronal_slices.gif", frames_coronal, fps=10)
nothing # hide
```

![shepp_logan_coronal_slices.gif](shepp_logan_coronal_slices.gif)

```@example imports
# Create sagittal slices GIF (loop through x-axis)
frames_sagittal = zeros(UInt8, nz, ny, nx)
for i in 1:nx
    slice = reverse(phantom_3d[i, :, :]', dims=1) # the first dimension of the slice is horizontal
    frames_sagittal[:, :, i] = map(x -> UInt8(round((clamp(x, 0.95, 1.05) - 0.95) / 0.1 * 255)), slice)
end

save("shepp_logan_sagittal_slices.gif", frames_sagittal, fps=10)
nothing # hide
```

![shepp_logan_sagittal_slices.gif](shepp_logan_sagittal_slices.gif)

## Intensity Variants

The package provides different intensity scaling options:

### CT Intensities (Original Shepp-Logan)

```@example imports
phantom_ct = create_shepp_logan_phantom(256, 256, :axial; intensities=CTSheppLoganIntensities())
jim(phantom_ct; title="CT Shepp-Logan", clim=(0.95, 1.05), yflip=false)
savefig("shepp_logan_ct.png"); nothing # hide
```

![shepp_logan_ct.png](shepp_logan_ct.png)

This uses the original Shepp & Logan (1974) attenuation coefficients adapted for CT imaging.

### MRI Intensities (Toft 1996)

```@example imports
phantom_mri = create_shepp_logan_phantom(256, 256, :axial; intensities=MRISheppLoganIntensities())
jim(phantom_mri; title="MRI Shepp-Logan", yflip=false)
savefig("shepp_logan_mri.png"); nothing # hide
```

![shepp_logan_mri.png](shepp_logan_mri.png)

These values from Toft's PhD thesis (1996) have a higher contrast and are common in MRI.

### Custom Intensities

You can create custom intensity values:

```@example imports
# Create custom intensities with your own values
custom_intensities = SheppLoganIntensities(
    skull=1.5,
    brain=0.5,
    right_big=-0.1,
    left_big=-0.1,
    top=0.2,
    middle_high=0.2,
    bottom_left=0.2,
    middle_low=0.2,
    bottom_center=0.2,
    bottom_right=0.2,
    extra_1=0.3,
    extra_2=-0.1
)

phantom_custom = create_shepp_logan_phantom(256, 256, :axial; intensities=custom_intensities)
jim(phantom_custom; title="Custom Intensities", yflip=false)
savefig("shepp_logan_custom.png"); nothing # hide
```

![shepp_logan_custom.png](shepp_logan_custom.png)

## Tissue Masking

Extract masks for specific anatomical regions:

```@example imports
# Create mask of the skull
skull_mask = create_shepp_logan_phantom(256, 256, :axial; intensities=SheppLoganMask(skull=true))
jim(skull_mask; title="Skull Mask", yflip=false)
savefig("shepp_logan_skull_mask.png"); nothing # hide
```

![shepp_logan_skull_mask.png](shepp_logan_skull_mask.png)

```@example imports
# Create mask of the brain
brain_mask = create_shepp_logan_phantom(256, 256, :axial; intensities=SheppLoganMask(brain=true))
jim(brain_mask; title="Brain Mask", yflip=false)
savefig("shepp_logan_brain_mask.png"); nothing # hide
```

![shepp_logan_brain_mask.png](shepp_logan_brain_mask.png)

```@example imports
# Create combined mask of brain structures
structures_mask = create_shepp_logan_phantom(256, 256, :axial; 
    intensities=SheppLoganMask(brain=true, right_big=true, left_big=true))
jim(structures_mask; title="Brain Structures", yflip=false)
savefig("shepp_logan_structures_mask.png"); nothing # hide
```

![shepp_logan_structures_mask.png](shepp_logan_structures_mask.png)

## Advanced Parameters

### Resolution and Field of View

Control the resolution and spatial extent:

```@example imports
# Low resolution
phantom_low = create_shepp_logan_phantom(64, 64, :axial)

# High resolution
phantom_high = create_shepp_logan_phantom(512, 512, :axial)

p1 = jim(phantom_low; title="Low Res (64×64)", clim=(0.95, 1.05), yflip=false)
p2 = jim(phantom_high; title="High Res (512×512)", clim=(0.95, 1.05), yflip=false)
plot(p1, p2, layout=(1,2), size=(1000,400))
savefig("shepp_logan_resolution.png"); nothing # hide
```

![shepp_logan_resolution.png](shepp_logan_resolution.png)

### Custom Field of View

```@example imports
# Smaller FOV (zoomed in)
phantom_small_fov = create_shepp_logan_phantom(256, 256, :axial; fov=(10.0, 10.0))

# Larger FOV (zoomed out)
phantom_large_fov = create_shepp_logan_phantom(256, 256, :axial; fov=(30.0, 30.0))

p1 = jim(phantom_small_fov; title="Small FOV (10cm)", clim=(0.95, 1.05), yflip=false)
p2 = jim(phantom_large_fov; title="Large FOV (30cm)", clim=(0.95, 1.05), yflip=false)
plot(p1, p2, layout=(1,2), size=(1000,400))
savefig("shepp_logan_fov.png"); nothing # hide
```

![shepp_logan_fov.png](shepp_logan_fov.png)

### Area Sampling

By default, each voxel holds the intensity at its center. With `supersample = s`, it holds the mean of `s` samples along each dimension of the image, so voxels at an edge get a value between the intensities of the two sides. This reduces the aliasing of the phantom in k-space, which matters when it is the ground truth of simulated MRI data. The rendering time grows with the number of samples. All phantoms support this keyword, but masks do not.

```@example imports
phantom_point = create_shepp_logan_phantom(64, 64, :axial)
phantom_area = create_shepp_logan_phantom(64, 64, :axial; supersample=4)

p1 = jim(phantom_point; title="Point sampling", clim=(0.95, 1.05), yflip=false)
p2 = jim(phantom_area; title="Area sampling (4×4)", clim=(0.95, 1.05), yflip=false)
plot(p1, p2, layout=(1,2), size=(1000,400))
savefig("shepp_logan_supersample.png"); nothing # hide
```

![shepp_logan_supersample.png](shepp_logan_supersample.png)

### Data Type

Control the output data type and create specific masks:

```@example imports
phantom_f32 = create_shepp_logan_phantom(256, 256, :axial; eltype=Float32)
phantom_f64 = create_shepp_logan_phantom(256, 256, :axial; eltype=Float64)

println("Float32: $(typeof(phantom_f32))")
println("Float64: $(typeof(phantom_f64))")
```


