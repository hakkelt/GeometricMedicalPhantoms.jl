# Writes the arrays that phantoms.test.mjs compares the module with, computed by Julia without WebAssembly:
#   julia --project=lib/wasm lib/javascript/tests/reference.jl
using GeometricMedicalPhantoms

const DIR = mkpath(joinpath(@__DIR__, "reference"))
save(name, array) = write(joinpath(DIR, name), array)
save(name, mask::BitArray) = save(name, Array{UInt8}(mask))

save("shepp_logan_ct", create_shepp_logan_phantom(48, 40, 32))
save("shepp_logan_mri", create_shepp_logan_phantom(64, 48, :sagittal; slice_position = 1.5, intensities = MRISheppLoganIntensities()))
save("shepp_logan_custom", create_shepp_logan_phantom(64, 48, :axial; intensities = SheppLoganIntensities(skull = 1.5)))
save("shepp_logan_mask", create_shepp_logan_phantom(64, 64, :axial; intensities = SheppLoganMask(skull = true)))

save("tubes_default", create_tubes_phantom(48, 40, 32))
geometry = TubesGeometry(outer_radius = 0.45, gap_fraction = 0.1)
intensities = TubesIntensities(outer_cylinder = 0.3, tube_fillings = [0.2, 0.5, 0.8])
save("tubes_custom", create_tubes_phantom(64, 48, :coronal; slice_position = 1.0, geometry, intensities))
save("tubes_mask", create_tubes_phantom(64, 64, :axial; intensities = TubesMask(tube_wall = true, tube_fillings = [false, true, false])))

_, respiratory_signal = generate_respiratory_signal(2.0, 5.0; respiratory_rate = 12.0)
physiology = CardiacPhysiology(lv_edv = 120.0)
_, cardiac_volumes = generate_cardiac_signals(2.0, 5.0; heart_rate = 80.0, physiology)
save("respiratory_signal", respiratory_signal)
save("cardiac_signals", reduce(vcat, values(cardiac_volumes)))
save("torso_static", create_torso_phantom(48, 40, 32))
save("torso_motion", create_torso_phantom(64, 48, :coronal; respiratory_signal, cardiac_volumes))
save("torso_volume_motion", create_torso_phantom(32, 32, 32; cardiac_volumes))
save("torso_mask", create_torso_phantom(48, 40, 32; respiratory_signal, intensities = TorsoMask(lung = true)))
