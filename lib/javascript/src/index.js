import { instantiate } from '../dist/whisk.mjs';
import * as fields from '../dist/fields.js';

const PLANES = { axial: 0, coronal: 1, sagittal: 2 };
const CHAMBERS = ['lv', 'rv', 'la', 'ra'];
const NULL = 0n;

/** True if this browser can run the module: 64-bit WebAssembly memory is needed. */
export function isSupported() {
  try {
    // A module that has nothing but a 64-bit memory
    return WebAssembly.validate(new Uint8Array([0, 0x61, 0x73, 0x6d, 1, 0, 0, 0, 5, 3, 1, 4, 1]));
  } catch {
    return false;
  }
}

function checkNames(object, names, what) {
  for (const name of Object.keys(object))
    if (!names.includes(name)) throw new RangeError(`${what} has no field ${name}${names.length ? `; the fields are ${names.join(', ')}` : ''}`);
}

/**
 * The phantoms and signals of GeometricMedicalPhantoms. A phantom is `{ data, shape }`, with `data` in
 * column-major order: the first index changes fastest. `data` is a Float32Array of intensities, or a
 * Uint8Array of zeros and ones for a mask.
 */
export class Phantoms {
  #exports;
  #memory;
  #allocated = [];

  /** `wasm` is the module: a URL, a Response, its bytes, or a compiled WebAssembly.Module. */
  static async load(wasm = new URL('../dist/geomphantoms.wasm', import.meta.url)) {
    if (!isSupported()) throw new Error('64-bit WebAssembly memory is not available; use Chrome or Edge, version 137 or newer');
    let source = wasm;
    if (typeof source === 'string' || source instanceof URL) source = await fetch(source);
    if (source instanceof Response) {
      if (!source.ok) throw new Error(`${source.url}: ${source.status} ${source.statusText}`);
      source = await source.arrayBuffer();
    }
    return new Phantoms(await instantiate(source, { remember: false }));
  }

  /** Use `Phantoms.load`, or pass a module that Whisk instantiated and that has the functions of the C interface. */
  constructor({ exports, memory }) {
    this.#exports = exports;
    this.#memory = memory;
  }

  get version() {
    return this.#text(this.#exports.gmp_version());
  }

  /** Size of the memory of the module in bytes. It grows when necessary and never shrinks. */
  get memorySize() {
    return this.#memory.buffer.byteLength;
  }

  /**
   * Shepp-Logan phantom of `size`, [nx, ny] for a slice and [nx, ny, nz] for a volume.
   * `intensities` is 'ct', 'mri', or an object with the intensities that differ from 'ct'.
   * `mask` is an object with the parts to select, such as `{ skull: true }`.
   */
  sheppLogan(size, { intensities = 'ct', mask, ...slice } = {}) {
    return this.#phantom('shepp_logan', size, slice, mask, (T, given) => {
      const mri = given === 'mri';
      return this.#parameters(T, fields.SheppLoganIntensities, mri || given === 'ct' ? {} : given,
        mri ? 'gmp_shepp_logan_mri_default' : 'gmp_shepp_logan_ct_default', 'SheppLoganIntensities');
    }, intensities);
  }

  /** Tubes phantom. `tube_fillings` of `intensities` or `mask` sets the number of tubes. */
  tubes(size, { geometry = {}, intensities = {}, mask, ...slice } = {}) {
    return this.#phantom('tubes', size, slice, mask, (T, given) => this.#tubesParameters(T, given), intensities, () => [
      this.#parameters(Float64Array, fields.TubesGeometry, geometry, 'gmp_tubes_geometry_default', 'TubesGeometry'),
    ]);
  }

  /**
   * Torso phantom. With `respiratorySignal` (lung volumes in liters) or `cardiacVolumes`
   * (`{ lv, rv, la, ra }` in mL), the last dimension of the result is the time.
   */
  torso(size, { respiratorySignal, cardiacVolumes, intensities = {}, mask, ...slice } = {}) {
    const signals = [respiratorySignal, ...CHAMBERS.map((name) => cardiacVolumes?.[name])];
    if (cardiacVolumes && signals.slice(1).some((s) => !s)) throw new RangeError('cardiacVolumes needs lv, rv, la and ra');
    const lengths = [...new Set(signals.filter(Boolean).map((s) => s.length))];
    if (lengths.length > 1) throw new RangeError('the motion signals differ in length');
    if (lengths[0] === 0) throw new RangeError('the motion signals are empty');
    return this.#phantom('torso', size, slice, mask, (T, given) =>
      this.#parameters(T, fields.TorsoIntensities, given, 'gmp_torso_intensities_default', 'TorsoIntensities'),
    intensities, () => [lengths[0] ?? 0, ...signals.map((s) => (s ? this.#store(Float64Array, s) : NULL))], lengths);
  }

  /** Lung volume in liters: `{ t, volume }`. */
  respiratorySignal({ duration = 10, fs = 50, respiratoryRate = 15, physiology = {} } = {}) {
    const [t, volume] = this.#signal('gmp_generate_respiratory_signal', 2, duration, fs, respiratoryRate, () =>
      this.#parameters(Float64Array, fields.RespiratoryPhysiology, physiology, 'gmp_respiratory_physiology_default', 'RespiratoryPhysiology'));
    return { t, volume };
  }

  /** Volumes of the heart chambers in mL: `{ t, volumes: { lv, rv, la, ra } }`. */
  cardiacSignals({ duration = 10, fs = 50, heartRate = 70, physiology = {} } = {}) {
    const [t, lv, rv, la, ra] = this.#signal('gmp_generate_cardiac_signals', 5, duration, fs, heartRate, () =>
      this.#parameters(Float64Array, fields.CardiacPhysiology, physiology, 'gmp_cardiac_physiology_default', 'CardiacPhysiology'));
    return { t, volumes: { lv, rv, la, ra } };
  }

  // The memory can grow in a call, which detaches the buffer read before, so views are made anew for each use.
  #view(T, address, length) {
    return new T(this.#memory.buffer, Number(address), length);
  }

  #allocate(bytes) {
    const address = this.#exports.malloc(BigInt(Math.max(bytes, 1)));
    if (address === NULL) throw new RangeError('not enough memory');
    this.#allocated.push(address);
    return address;
  }

  #store(T, values) {
    const address = this.#allocate(values.length * T.BYTES_PER_ELEMENT);
    this.#view(T, address, values.length).set(values);
    return address;
  }

  // Runs `f` and frees what it allocated
  #scope(f) {
    try {
      return f();
    } finally {
      for (const address of this.#allocated.splice(0)) this.#exports.free(address);
    }
  }

  #text(address) {
    const bytes = new Uint8Array(this.#memory.buffer, Number(address));
    return new TextDecoder().decode(bytes.slice(0, bytes.indexOf(0)));
  }

  #check(status) {
    if (status !== 0) throw new RangeError(this.#text(this.#exports.gmp_last_error()));
  }

  // Numbers start from the defaults of the package, and masks (`T` = Uint8Array) from `false`.
  #parameters(T, names, given, defaults, what) {
    checkNames(given, names, what);
    const address = this.#store(T, new T(names.length));
    if (T === Float64Array) this.#exports[defaults](address);
    const view = this.#view(T, address, names.length);
    for (const [name, value] of Object.entries(given)) view[names.indexOf(name)] = value;
    return address;
  }

  // The struct GmpTubesIntensities or GmpTubesMask: two values, the address of the fillings and their number
  #tubesParameters(T, { tube_fillings, ...given }) {
    const names = ['outer_cylinder', 'tube_wall'];
    checkNames(given, names, 'TubesIntensities');
    const isMask = T === Uint8Array;
    if (isMask && !tube_fillings) tube_fillings = new Array(6).fill(false);
    const n = tube_fillings?.length ?? 6;
    const address = this.#allocate(32);
    const fillings = this.#store(T, new T(n));
    const pointer = Number(address) + (isMask ? 8 : 16);
    if (isMask) {
      this.#view(T, address, 24).fill(0);
      this.#view(BigInt64Array, pointer, 1)[0] = fillings;
      this.#view(Int32Array, pointer + 8, 1)[0] = n;
    } else {
      this.#exports.gmp_tubes_intensities_default(address, fillings, n);
    }
    if (tube_fillings) this.#view(T, fillings, n).set(tube_fillings);
    const values = this.#view(T, address, 2);
    for (const [name, value] of Object.entries(given)) values[names.indexOf(name)] = value;
    return address;
  }

  #phantom(name, size, { plane, slicePosition = 0, ...unknown }, mask, parameters, intensities, extra = () => [], time = []) {
    checkNames(unknown, [], 'the options');
    if (![2, 3].includes(size.length) || !size.every((n) => Number.isInteger(n) && n > 0))
      throw new RangeError('size must be two or three positive whole numbers');
    const isSlice = size.length === 2;
    if (!isSlice && (plane !== undefined || slicePosition !== 0)) throw new RangeError('plane and slicePosition are for slices');
    if (isSlice && plane !== undefined && !Object.hasOwn(PLANES, plane)) throw new RangeError("plane must be 'axial', 'coronal' or 'sagittal'");
    const T = mask ? Uint8Array : Float32Array;
    const shape = [...size, ...time];
    const length = shape.reduce((a, b) => a * b, 1);
    return this.#scope(() => {
      const more = extra();
      const parts = mask ? parameters(Uint8Array, mask) : parameters(Float64Array, intensities);
      const out = this.#allocate(length * T.BYTES_PER_ELEMENT);
      const f = this.#exports[`gmp_create_${name}_${mask ? 'mask' : 'phantom'}_${size.length}d`];
      this.#check(f(...size, ...(isSlice ? [PLANES[plane ?? 'axial'], slicePosition] : []), ...more, parts, out));
      return { data: this.#view(T, out, length).slice(), shape };
    });
  }

  #signal(name, count, duration, fs, rate, physiology) {
    return this.#scope(() => {
      const n = this.#exports.gmp_signal_length(duration, fs);
      if (n < 0) this.#check(n);
      const outputs = Array.from({ length: count }, () => this.#allocate(n * 8));
      this.#check(this.#exports[name](duration, fs, rate, physiology(), ...outputs, n));
      return outputs.map((address) => this.#view(Float64Array, address, n).slice());
    });
  }
}
