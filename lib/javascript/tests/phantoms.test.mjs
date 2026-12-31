// Needs the module (lib/wasm/build.jl) and the arrays to compare with (reference.jl).
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { before, test } from 'node:test';
import { Phantoms, isSupported } from '../src/index.js';

const read = (path) => new Uint8Array(readFileSync(new URL(path, import.meta.url)));
let phantoms;
before(async () => {
  phantoms = await Phantoms.load(read('../dist/geomphantoms.wasm'));
});

const signals = () => ({
  respiratorySignal: phantoms.respiratorySignal({ duration: 2, fs: 5, respiratoryRate: 12 }).volume,
  cardiacVolumes: phantoms.cardiacSignals({ duration: 2, fs: 5, heartRate: 80, physiology: { lv_edv: 120 } }).volumes,
});

const CASES = {
  shepp_logan_ct: [[48, 40, 32], () => phantoms.sheppLogan([48, 40, 32])],
  shepp_logan_mri: [[64, 48], () => phantoms.sheppLogan([64, 48], { plane: 'sagittal', slicePosition: 1.5, intensities: 'mri' })],
  shepp_logan_custom: [[64, 48], () => phantoms.sheppLogan([64, 48], { intensities: { skull: 1.5 } })],
  shepp_logan_mask: [[64, 64], () => phantoms.sheppLogan([64, 64], { mask: { skull: true } })],
  tubes_default: [[48, 40, 32], () => phantoms.tubes([48, 40, 32])],
  tubes_custom: [[64, 48], () => phantoms.tubes([64, 48], {
    plane: 'coronal', slicePosition: 1, geometry: { outer_radius: 0.45, gap_fraction: 0.1 },
    intensities: { outer_cylinder: 0.3, tube_fillings: [0.2, 0.5, 0.8] },
  })],
  tubes_mask: [[64, 64], () => phantoms.tubes([64, 64], { mask: { tube_wall: true, tube_fillings: [false, true, false] } })],
  torso_static: [[48, 40, 32], () => phantoms.torso([48, 40, 32])],
  torso_motion: [[64, 48, 10], () => phantoms.torso([64, 48], { plane: 'coronal', ...signals() })],
  torso_volume_motion: [[32, 32, 32, 10], () => phantoms.torso([32, 32, 32], { cardiacVolumes: signals().cardiacVolumes })],
  torso_mask: [[48, 40, 32, 10], () => phantoms.torso([48, 40, 32], { respiratorySignal: signals().respiratorySignal, mask: { lung: true } })],
};
for (const [name, [shape, create]] of Object.entries(CASES)) {
  test(name, () => {
    const result = create();
    assert.deepEqual(result.shape, shape);
    assert.equal(result.data.constructor, name.endsWith('mask') ? Uint8Array : Float32Array);
    const expected = new result.data.constructor(read(`reference/${name}`).buffer);
    assert.equal(result.data.length, expected.length);
    assert.ok(new Set(expected).size > 1);
    // Rounding can move a voxel at the surface of a shape to the other side, and changes the sums of the
    // Shepp-Logan phantom.
    const different = expected.reduce((n, value, i) => n + (Math.abs(value - result.data[i]) > 1e-5), 0);
    assert.ok(different <= 1e-4 * expected.length, `${different} of ${expected.length} voxels differ`);
  });
}

test('signals', () => {
  const { respiratorySignal, cardiacVolumes } = signals();
  const { lv, rv, la, ra } = cardiacVolumes;
  for (const [name, values] of [['respiratory_signal', [...respiratorySignal]], ['cardiac_signals', [...lv, ...rv, ...la, ...ra]]]) {
    const expected = new Float64Array(read(`reference/${name}`).buffer);
    assert.equal(values.length, expected.length);
    values.forEach((value, i) => assert.ok(Math.abs(value - expected[i]) < 1e-9));
  }
  assert.deepEqual([...phantoms.respiratorySignal({ duration: 0.4, fs: 10 }).t].map((t) => t.toFixed(3)), ['0.000', '0.100', '0.200', '0.300']);
});

test('errors', () => {
  const rejects = (f, message) => assert.throws(f, { name: 'RangeError', message });
  rejects(() => phantoms.torso([64, 64], { respiratorySignal: [500] }), /lung volume in liters/);
  rejects(() => phantoms.tubes([64, 64], { geometry: { outer_radius: -1 } }), /outer_radius/);
  rejects(() => phantoms.torso([64, 64], { mask: { lungs: true } }), /no field lungs/);
  rejects(() => phantoms.tubes([64, 64], { plain: 'axial' }), /no field plain/);
  rejects(() => phantoms.sheppLogan([64, 64], { plane: 'oblique' }), /plane must be/);
  rejects(() => phantoms.sheppLogan([64, 64, 64], { plane: 'axial' }), /for slices/);
  rejects(() => phantoms.sheppLogan([64]), /size must be/);
  rejects(() => phantoms.torso([64, 64], { cardiacVolumes: { lv: [80] } }), /needs lv, rv, la and ra/);
  rejects(() => phantoms.torso([64, 64], { respiratorySignal: [2.5, 2.6], cardiacVolumes: { lv: [80], rv: [80], la: [40], ra: [40] } }), /differ in length/);
  rejects(() => phantoms.respiratorySignal({ duration: -1 }), /duration/);
});

test('repeated calls do not use more memory', () => {
  const create = () => phantoms.torso([128, 128, 64]);
  for (let i = 0; i < 20; i++) create();
  const size = phantoms.memorySize;
  for (let i = 0; i < 60; i++) create();
  assert.equal(phantoms.memorySize, size);
});

test('general', () => {
  assert.ok(isSupported());
  assert.match(phantoms.version, /^\d+\.\d+\.\d+/);
});
