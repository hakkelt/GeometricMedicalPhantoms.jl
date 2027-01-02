"""
geometric_medical_phantoms.py
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
Pure-ctypes Python bindings for the GeometricMedicalPhantoms shared library.

Usage example::

    from geometric_medical_phantoms import GMPLib, TorsoMask
    import numpy as np

    lib = GMPLib()

    # Shepp-Logan phantom with CT default intensities
    ti = lib.shepp_logan_ct_default()
    phantom = lib.create_shepp_logan_phantom_3d(128, 128, 128, ti)  # np.ndarray (128,128,128)

    # Respiratory signal
    phys = lib.respiratory_physiology_default()
    t, sig = lib.generate_respiratory_signal(60.0, 50.0, 15.0, phys)

    # Dynamic torso phantom
    ti = lib.torso_intensities_default()
    torso = lib.create_torso_phantom_3d(64, 64, 64, resp_signal=sig, intensities=ti)

    # Mask of the lungs (dtype bool)
    lungs = lib.create_torso_phantom_3d(64, 64, 64, intensities=TorsoMask(lung=True))

The library data layout uses column-major (Fortran/Julia) order in memory.
numpy arrays returned by this module follow that convention: the first index
varies fastest.  For conventional (C-order) access transpose as needed.
"""

from __future__ import annotations

import ctypes
import os
import platform
import signal
import sys
from ctypes import POINTER, c_bool, c_double, c_float, c_int, c_char_p
from dataclasses import astuple, dataclass, field
from typing import Optional, Tuple, Union

import numpy as np

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

def _find_lib(search_dir: Optional[str] = None) -> str:
    """Locate the shared library relative to this file or in search_dir."""
    suffixes = {
        "Linux":   "libgeomphantoms.so",
        "Darwin":  "libgeomphantoms.dylib",
        "Windows": "geomphantoms.dll",
    }
    name = suffixes.get(platform.system(), "libgeomphantoms.so")

    candidates = []
    if search_dir:
        candidates.append(os.path.join(search_dir, name))

    here = os.path.dirname(os.path.abspath(__file__))
    candidates += [
        # Installed binary wheel: lib/ is bundled inside the package directory.
        os.path.join(here, "lib", name),
        # Development layout: lib/python/src/geometric_medical_phantoms/ → lib/build/
        os.path.join(here, "..", "..", "..", "build", "bin" if platform.system() == "Windows" else "lib", name),
        name,  # rely on LD_LIBRARY_PATH / PATH
    ]
    for path in candidates:
        if os.path.isfile(path):
            return os.path.abspath(path)
    return name  # let ctypes try its own search


def _bundled_libstdcxx(lib_path: str) -> Optional[str]:
    """Path of the libstdc++ that is installed with the library on Linux."""
    julia_dir = os.path.join(os.path.dirname(os.path.abspath(lib_path)), "julia")
    if platform.system() != "Linux" or not os.path.isdir(julia_dir):
        return None
    names = sorted(f for f in os.listdir(julia_dir) if f.startswith("libstdc++.so.6"))
    return os.path.join(julia_dir, names[-1]) if names else None


def _load_library(lib_path: str) -> ctypes.CDLL:
    """Load the shared library.

    The Julia runtime can need a newer libstdc++ than the one of the system. If
    the process has already loaded the latter, for example with another Python
    package, the library cannot be loaded, and only ``LD_PRELOAD`` can select the
    bundled version. A script is then started again with this variable. In an
    interactive session, this would discard its state, so it is an error there.
    """
    try:
        return ctypes.CDLL(lib_path)
    except OSError as error:
        if not os.path.isfile(lib_path):
            raise OSError(
                f"The compiled library {lib_path} was not found. The package contains it on Linux with glibc 2.28 or "
                "newer (x86-64 and ARM64), macOS 11 or newer, and Windows x86-64. On other systems, build it from source and pass "
                "its path to GMPLib: "
                "https://hakkelt.github.io/GeometricMedicalPhantoms.jl/stable/bindings/python/#From-source"
            ) from error
        bundled = _bundled_libstdcxx(lib_path)
        if "GLIBCXX" not in str(error) or bundled is None or os.environ.get("_GMP_STDC_PRELOADED"):
            raise
        existing = os.environ.get("LD_PRELOAD", "")
        preload = f"{bundled}:{existing}" if existing else bundled
        if not os.path.isfile(sys.argv[0]) or hasattr(sys, "ps1") or "ipykernel" in sys.modules:
            raise OSError(
                "The system libstdc++ is too old for the library. "
                f"Start Python with the environment variable LD_PRELOAD={preload}"
            ) from error
        os.environ["LD_PRELOAD"] = preload
        os.environ["_GMP_STDC_PRELOADED"] = "1"
        # The process is replaced without writing the buffered output.
        sys.stdout.flush()
        sys.stderr.flush()
        os.execv(sys.executable, sys.orig_argv if hasattr(sys, "orig_argv") else [sys.executable] + sys.argv)


_console_handler = None  # keeps the callback of _forward_console_events alive


def _forward_console_events() -> None:
    """Make Python handle Ctrl-C and Ctrl-Break in a Windows console again.

    With several threads, Julia installs a console handler that keeps these events from Python.
    """
    global _console_handler
    if platform.system() != "Windows" or _console_handler is not None:
        return
    signals = {0: signal.SIGINT, 1: signal.SIGBREAK}  # by CTRL_C_EVENT and CTRL_BREAK_EVENT

    @ctypes.WINFUNCTYPE(ctypes.c_int, ctypes.c_ulong)
    def handler(event):
        if event not in signals:
            return 0
        signal.raise_signal(signals[event])
        return 1

    if ctypes.WinDLL("kernel32").SetConsoleCtrlHandler(handler, 1):
        _console_handler = handler


# ---------------------------------------------------------------------------
# ctypes struct definitions  (must match geometric_medical_phantoms.h)
# ---------------------------------------------------------------------------

class _RespiratoryPhysiology(ctypes.Structure):
    _fields_ = [
        ("min_volume",   c_double),
        ("max_volume",   c_double),
        ("asym_amp",     c_double),
        ("amp_mod_amp",  c_double),
        ("amp_mod_freq", c_double),
        ("rr_var_amp",   c_double),
        ("rr_var_freq",  c_double),
    ]


class _CardiacPhysiology(ctypes.Structure):
    _fields_ = [
        ("lv_edv",            c_double),
        ("lv_esv",            c_double),
        ("rv_edv",            c_double),
        ("rv_esv",            c_double),
        ("la_min",            c_double),
        ("la_max",            c_double),
        ("ra_min",            c_double),
        ("ra_max",            c_double),
        ("hr_var_amp",        c_double),
        ("hr_var_freq",       c_double),
        ("v_amp_amp",         c_double),
        ("v_amp_freq",        c_double),
        ("a_amp_amp",         c_double),
        ("a_amp_freq",        c_double),
        ("bw_amp",            c_double),
        ("bw_freq",           c_double),
        ("s_frac_base",       c_double),
        ("s_frac_mod_amp",    c_double),
        ("s_frac_mod_freq",   c_double),
        ("ventricular_ejection_power", c_double),
        ("lv_filling_power",  c_double),
        ("rv_filling_power",  c_double),
        ("atrial_fill_power", c_double),
        ("atrial_emptying_power", c_double),
        ("atrial_phase_shift", c_double),
        ("atrial_bw_coupling", c_double),
        ("lv_kick_amp_frac",  c_double),
        ("lv_kick_center",    c_double),
        ("lv_kick_width",     c_double),
        ("rv_kick_amp_frac",  c_double),
        ("rv_kick_center",    c_double),
        ("rv_kick_width",     c_double),
        ("la_contr_amp_frac", c_double),
        ("la_contr_center",   c_double),
        ("la_contr_width",    c_double),
        ("ra_contr_amp_frac", c_double),
        ("ra_contr_center",   c_double),
        ("ra_contr_width",    c_double),
    ]


class _TorsoIntensities(ctypes.Structure):
    _fields_ = [
        ("lung",          c_double),
        ("heart",         c_double),
        ("vessels_blood", c_double),
        ("bones",         c_double),
        ("liver",         c_double),
        ("stomach",       c_double),
        ("body",          c_double),
        ("lv_blood",      c_double),
        ("rv_blood",      c_double),
        ("la_blood",      c_double),
        ("ra_blood",      c_double),
    ]


class _TubesGeometry(ctypes.Structure):
    _fields_ = [
        ("outer_radius",          c_double),
        ("outer_height",          c_double),
        ("tubes_height_fraction", c_double),
        ("tube_wall_thickness",   c_double),
        ("gap_fraction",          c_double),
    ]


class _TubesIntensities(ctypes.Structure):
    _fields_ = [
        ("outer_cylinder", c_double),
        ("tube_wall",      c_double),
        ("tube_fillings",  POINTER(c_double)),
        ("n_tubes",        c_int),
    ]


class _SheppLoganIntensities(ctypes.Structure):
    _fields_ = [
        ("skull",         c_double),
        ("brain",         c_double),
        ("right_big",     c_double),
        ("left_big",      c_double),
        ("top",           c_double),
        ("middle_high",   c_double),
        ("bottom_left",   c_double),
        ("middle_low",    c_double),
        ("bottom_center", c_double),
        ("bottom_right",  c_double),
        ("extra_1",       c_double),
        ("extra_2",       c_double),
    ]


class _TorsoMask(ctypes.Structure):
    _fields_ = [(name, c_bool) for name, _ in _TorsoIntensities._fields_]


class _TubesMask(ctypes.Structure):
    _fields_ = [
        ("outer_cylinder", c_bool),
        ("tube_wall",      c_bool),
        ("tube_fillings",  POINTER(c_bool)),
        ("n_tubes",        c_int),
    ]


class _SheppLoganMask(ctypes.Structure):
    _fields_ = [(name, c_bool) for name, _ in _SheppLoganIntensities._fields_]


# ---------------------------------------------------------------------------
# Public dataclasses (user-facing)
#
# The fields are in the same order as in the ctypes structs. The defaults repeat
# those of the library, which lib/test/smoke_test_python.py checks.
# ---------------------------------------------------------------------------

@dataclass
class RespiratoryPhysiology:
    min_volume: float = 2.4
    max_volume: float = 3.0
    asym_amp: float = 0.2
    amp_mod_amp: float = 0.15
    amp_mod_freq: float = 0.05
    rr_var_amp: float = 0.03
    rr_var_freq: float = 0.03

    def _to_c(self) -> _RespiratoryPhysiology:
        return _RespiratoryPhysiology(*astuple(self))


@dataclass
class CardiacPhysiology:
    lv_edv: float = 130.0
    lv_esv: float = 55.0
    rv_edv: float = 140.0
    rv_esv: float = 65.0
    la_min: float = 30.0
    la_max: float = 60.0
    ra_min: float = 30.0
    ra_max: float = 60.0
    hr_var_amp: float = 0.03
    hr_var_freq: float = 0.1
    v_amp_amp: float = 0.0
    v_amp_freq: float = 0.08
    a_amp_amp: float = 0.02
    a_amp_freq: float = 0.09
    bw_amp: float = 0.0
    bw_freq: float = 0.03
    s_frac_base: float = 0.35
    s_frac_mod_amp: float = 0.08
    s_frac_mod_freq: float = 0.1
    ventricular_ejection_power: float = 3.0
    lv_filling_power: float = 2.2
    rv_filling_power: float = 2.0
    atrial_fill_power: float = 1.5
    atrial_emptying_power: float = 3.0
    atrial_phase_shift: float = 0.7
    atrial_bw_coupling: float = 0.8
    lv_kick_amp_frac: float = 0.07
    lv_kick_center: float = 0.92
    lv_kick_width: float = 0.04
    rv_kick_amp_frac: float = 0.06
    rv_kick_center: float = 0.92
    rv_kick_width: float = 0.05
    la_contr_amp_frac: float = 0.15
    la_contr_center: float = 0.95
    la_contr_width: float = 0.03
    ra_contr_amp_frac: float = 0.12
    ra_contr_center: float = 0.95
    ra_contr_width: float = 0.03

    def _to_c(self) -> _CardiacPhysiology:
        return _CardiacPhysiology(*astuple(self))


@dataclass
class TorsoIntensities:
    lung: float = 0.08
    heart: float = 0.65
    vessels_blood: float = 1.0
    bones: float = 0.85
    liver: float = 0.55
    stomach: float = 0.9
    body: float = 0.25
    lv_blood: float = 0.98
    rv_blood: float = 0.99
    la_blood: float = 0.97
    ra_blood: float = 0.96

    def _to_c(self) -> _TorsoIntensities:
        return _TorsoIntensities(*astuple(self))


@dataclass
class TubesGeometry:
    outer_radius: float = 0.4
    outer_height: float = 0.8
    tubes_height_fraction: float = 0.9
    tube_wall_thickness: float = 0.02
    gap_fraction: float = 0.3

    def _to_c(self) -> _TubesGeometry:
        return _TubesGeometry(*astuple(self))


@dataclass
class TubesIntensities:
    outer_cylinder: float = 0.25
    tube_wall: float = 0.0
    tube_fillings: list = field(default_factory=lambda: [0.1, 0.3, 0.5, 0.7, 0.9, 1.0])

    def _to_c(self):
        """Returns (struct, backing_array) — keep both alive during the call."""
        n = len(self.tube_fillings)
        arr = (c_double * n)(*self.tube_fillings)
        s = _TubesIntensities(
            self.outer_cylinder,
            self.tube_wall,
            arr,
            c_int(n),
        )
        return s, arr


@dataclass
class SheppLoganIntensities:
    skull: float = 2.0
    brain: float = -0.98
    right_big: float = -0.02
    left_big: float = -0.02
    top: float = 0.01
    middle_high: float = 0.01
    bottom_left: float = 0.01
    middle_low: float = 0.01
    bottom_center: float = 0.01
    bottom_right: float = 0.01
    extra_1: float = 0.02
    extra_2: float = -0.02

    def _to_c(self) -> _SheppLoganIntensities:
        return _SheppLoganIntensities(*astuple(self))

    @staticmethod
    def ct_default() -> "SheppLoganIntensities":
        """Original CT intensities (Shepp & Logan 1974)."""
        return SheppLoganIntensities()

    @staticmethod
    def mri_default() -> "SheppLoganIntensities":
        """Toft's MRI-adapted intensities."""
        return SheppLoganIntensities(
            skull=1.0, brain=-0.8, right_big=-0.2, left_big=-0.2,
            top=0.1, middle_high=0.1, bottom_left=0.1, middle_low=0.1,
            bottom_center=0.1, bottom_right=0.1, extra_1=0.1, extra_2=-0.1,
        )


# Axis constants
AXIS_AXIAL    = 0
AXIS_CORONAL  = 1
AXIS_SAGITTAL = 2


@dataclass
class TorsoMask:
    """Selects tissues of the torso phantom."""

    lung: bool = False
    heart: bool = False
    vessels_blood: bool = False
    bones: bool = False
    liver: bool = False
    stomach: bool = False
    body: bool = False
    lv_blood: bool = False
    rv_blood: bool = False
    la_blood: bool = False
    ra_blood: bool = False

    def _to_c(self) -> _TorsoMask:
        return _TorsoMask(*astuple(self))


@dataclass
class TubesMask:
    """Selects parts of the tubes phantom.

    The number of tubes is the length of ``tube_fillings``, so it has to be the same
    as in the :class:`TubesIntensities` of the phantom that the mask belongs to.
    """

    outer_cylinder: bool = False
    tube_wall: bool = False
    tube_fillings: list = field(default_factory=lambda: [False] * 6)

    def _to_c(self):
        """Returns (struct, backing_array) — keep both alive during the call."""
        n = len(self.tube_fillings)
        arr = (c_bool * n)(*self.tube_fillings)
        return _TubesMask(self.outer_cylinder, self.tube_wall, arr, n), arr


@dataclass
class SheppLoganMask:
    """Selects ellipsoids of the Shepp-Logan phantom."""

    skull: bool = False
    brain: bool = False
    right_big: bool = False
    left_big: bool = False
    top: bool = False
    middle_high: bool = False
    bottom_left: bool = False
    middle_low: bool = False
    bottom_center: bool = False
    bottom_right: bool = False
    extra_1: bool = False
    extra_2: bool = False

    def _to_c(self) -> _SheppLoganMask:
        return _SheppLoganMask(*astuple(self))


# ---------------------------------------------------------------------------
# Main wrapper class
# ---------------------------------------------------------------------------

class GMPLib:
    """
    Python interface to the GeometricMedicalPhantoms shared library.

    Parameters
    ----------
    lib_path : str, optional
        Path to the shared library.  If omitted the library is searched next
        to this file (see _find_lib).
    num_threads : int, optional
        Number of threads that render the frames of a torso phantom with motion
        signals.  The default is 1.  See :attr:`num_threads`.
    max_threads : int, optional
        Largest value that :attr:`num_threads` can have.  The first ``GMPLib`` of
        a process fixes it.  By default, it is 1 if that ``GMPLib`` uses one
        thread, and otherwise the number of available cores, or ``num_threads``
        if that is larger.
    """

    def __init__(
        self,
        lib_path: Optional[str] = None,
        num_threads: Optional[int] = None,
        max_threads: Optional[int] = None,
    ) -> None:
        path = lib_path or _find_lib()
        self._lib = _load_library(path)
        self._setup_signatures()
        if max_threads is not None:
            if self._lib.gmp_set_max_threads(max_threads) != 0:
                raise ValueError(
                    f"max_threads cannot be {max_threads}: it must be at least 1, and it cannot "
                    "change after the first GMPLib of this process"
                )
            self._forward_console_events_if_threaded()
        if num_threads is not None:
            self.num_threads = num_threads
        self._lib.gmp_init()
        self._forward_console_events_if_threaded()

    @property
    def num_threads(self) -> int:
        """Number of threads that render the frames of a torso phantom.

        It can be changed at any time, from 1 to :attr:`max_threads`.
        """
        return self._lib.gmp_get_num_threads()

    @num_threads.setter
    def num_threads(self, n: int) -> None:
        if self._lib.gmp_set_num_threads(n) != 0:
            raise ValueError(
                f"cannot use {n} threads: the number must be at least 1 and at most max_threads. "
                "The first GMPLib of a process fixes the largest number, see its max_threads argument"
            )

    @property
    def max_threads(self) -> int:
        """Largest value of :attr:`num_threads`, fixed for the process."""
        return self._lib.gmp_get_max_threads()

    # ------------------------------------------------------------------
    # Private helpers
    # ------------------------------------------------------------------

    def _forward_console_events_if_threaded(self) -> None:
        if self.max_threads > 1:
            _forward_console_events()

    def _setup_signatures(self) -> None:
        lib = self._lib

        lib.gmp_version.restype  = c_char_p
        lib.gmp_version.argtypes = []

        lib.gmp_last_error.restype  = c_char_p
        lib.gmp_last_error.argtypes = []

        lib.gmp_init.restype  = c_int
        lib.gmp_init.argtypes = []

        lib.gmp_set_num_threads.restype  = c_int
        lib.gmp_set_num_threads.argtypes = [c_int]

        lib.gmp_get_num_threads.restype  = c_int
        lib.gmp_get_num_threads.argtypes = []

        lib.gmp_set_max_threads.restype  = c_int
        lib.gmp_set_max_threads.argtypes = [c_int]

        lib.gmp_get_max_threads.restype  = c_int
        lib.gmp_get_max_threads.argtypes = []

        lib.gmp_signal_length.restype  = c_int
        lib.gmp_signal_length.argtypes = [c_double, c_double]

        lib.gmp_respiratory_physiology_default.restype  = None
        lib.gmp_respiratory_physiology_default.argtypes = [POINTER(_RespiratoryPhysiology)]

        lib.gmp_cardiac_physiology_default.restype  = None
        lib.gmp_cardiac_physiology_default.argtypes = [POINTER(_CardiacPhysiology)]

        lib.gmp_torso_intensities_default.restype  = None
        lib.gmp_torso_intensities_default.argtypes = [POINTER(_TorsoIntensities)]

        lib.gmp_tubes_geometry_default.restype  = None
        lib.gmp_tubes_geometry_default.argtypes = [POINTER(_TubesGeometry)]

        lib.gmp_tubes_intensities_default.restype  = None
        lib.gmp_tubes_intensities_default.argtypes = [
            POINTER(_TubesIntensities), POINTER(c_double), c_int
        ]

        lib.gmp_shepp_logan_ct_default.restype  = None
        lib.gmp_shepp_logan_ct_default.argtypes = [POINTER(_SheppLoganIntensities)]

        lib.gmp_shepp_logan_mri_default.restype  = None
        lib.gmp_shepp_logan_mri_default.argtypes = [POINTER(_SheppLoganIntensities)]

        lib.gmp_generate_respiratory_signal.restype  = c_int
        lib.gmp_generate_respiratory_signal.argtypes = [
            c_double, c_double, c_double,
            POINTER(_RespiratoryPhysiology),
            POINTER(c_double), POINTER(c_double), c_int,
        ]

        lib.gmp_generate_cardiac_signals.restype  = c_int
        lib.gmp_generate_cardiac_signals.argtypes = [
            c_double, c_double, c_double,
            POINTER(_CardiacPhysiology),
            POINTER(c_double), POINTER(c_double), POINTER(c_double),
            POINTER(c_double), POINTER(c_double), c_int,
        ]

        # The functions for masks take a mask instead of the intensities and write bool values.
        sizes = {"3d": [c_int, c_int, c_int], "2d": [c_int, c_int, c_int, c_double]}
        signals = [c_int] + [POINTER(c_double)] * 5
        for kind, value, shepp_logan, tubes, torso in (
            ("phantom", c_float, _SheppLoganIntensities, _TubesIntensities, _TorsoIntensities),
            ("mask", c_bool, _SheppLoganMask, _TubesMask, _TorsoMask),
        ):
            for dims, size in sizes.items():
                for phantom, arguments in (
                    ("shepp_logan", [POINTER(shepp_logan)]),
                    ("tubes", [POINTER(_TubesGeometry), POINTER(tubes)]),
                    ("torso", signals + [POINTER(torso)]),
                ):
                    function = getattr(lib, f"gmp_create_{phantom}_{kind}_{dims}")
                    function.restype = c_int
                    function.argtypes = size + arguments + [POINTER(value)]

    def _last_error(self) -> str:
        return self._lib.gmp_last_error().decode(errors="replace")

    def _check(self, ret: int, name: str) -> None:
        if ret != 0:
            raise RuntimeError(f"{name} failed: {self._last_error()}")

    def _create(self, phantom: str, dims: str, shape: tuple, parts: ctypes.Structure, *args) -> np.ndarray:
        """Call gmp_create_<phantom>_<phantom or mask>_<dims> with the intensities or the mask and a new array."""
        is_mask = isinstance(parts, (_SheppLoganMask, _TubesMask, _TorsoMask))
        kind, dtype = ("mask", np.bool_) if is_mask else ("phantom", np.float32)
        name = f"gmp_create_{phantom}_{kind}_{dims}"
        array = np.empty(shape, dtype=dtype, order="F")
        function = getattr(self._lib, name)
        ret = function(*args, ctypes.byref(parts), array.ctypes.data_as(function.argtypes[-1]))
        self._check(ret, name)
        return array

    @staticmethod
    def _read_default(filler, struct_type, dataclass_type):
        s = struct_type()
        filler(ctypes.byref(s))
        return dataclass_type(*(getattr(s, name) for name, _ in s._fields_))

    @staticmethod
    def _signal_args(resp_signal, cardiac_lv, cardiac_rv, cardiac_la, cardiac_ra):
        """Return the number of frames, the shape of the time axis, and the pointers (or None) to the five signals."""
        signals = [
            None if s is None else np.ascontiguousarray(s, dtype=np.float64).ravel()
            for s in (resp_signal, cardiac_lv, cardiac_rv, cardiac_la, cardiac_ra)
        ]
        if len({s is None for s in signals[1:]}) > 1:
            raise ValueError("cardiac_lv, cardiac_rv, cardiac_la and cardiac_ra must be given together")
        lengths = {len(s) for s in signals if s is not None}
        if len(lengths) > 1 or 0 in lengths:
            raise ValueError("the signals must have the same non-zero length")
        pointers = [None if s is None else s.ctypes.data_as(POINTER(c_double)) for s in signals]
        return max(lengths, default=1), tuple(lengths), pointers

    # ------------------------------------------------------------------
    # Utility
    # ------------------------------------------------------------------

    def version(self) -> str:
        """Return the library version string."""
        return self._lib.gmp_version().decode()

    def signal_length(self, duration: float, fs: float) -> int:
        """Return the number of samples for a signal with given duration/fs."""
        n = self._lib.gmp_signal_length(duration, fs)
        if n < 0:
            raise ValueError(f"invalid duration {duration} or sampling frequency {fs}: {self._last_error()}")
        return n

    # ------------------------------------------------------------------
    # Default-filler factory methods
    # ------------------------------------------------------------------

    def respiratory_physiology_default(self) -> RespiratoryPhysiology:
        return self._read_default(self._lib.gmp_respiratory_physiology_default, _RespiratoryPhysiology, RespiratoryPhysiology)

    def cardiac_physiology_default(self) -> CardiacPhysiology:
        return self._read_default(self._lib.gmp_cardiac_physiology_default, _CardiacPhysiology, CardiacPhysiology)

    def torso_intensities_default(self) -> TorsoIntensities:
        return self._read_default(self._lib.gmp_torso_intensities_default, _TorsoIntensities, TorsoIntensities)

    def tubes_geometry_default(self) -> TubesGeometry:
        return self._read_default(self._lib.gmp_tubes_geometry_default, _TubesGeometry, TubesGeometry)

    def tubes_intensities_default(self, n_tubes: int = 6) -> TubesIntensities:
        arr = (c_double * n_tubes)()
        s = _TubesIntensities()
        self._lib.gmp_tubes_intensities_default(
            ctypes.byref(s), arr, c_int(n_tubes)
        )
        return TubesIntensities(s.outer_cylinder, s.tube_wall, list(arr))

    def shepp_logan_ct_default(self) -> SheppLoganIntensities:
        return self._read_default(self._lib.gmp_shepp_logan_ct_default, _SheppLoganIntensities, SheppLoganIntensities)

    def shepp_logan_mri_default(self) -> SheppLoganIntensities:
        return self._read_default(self._lib.gmp_shepp_logan_mri_default, _SheppLoganIntensities, SheppLoganIntensities)

    # ------------------------------------------------------------------
    # Signal generation
    # ------------------------------------------------------------------

    def generate_respiratory_signal(
        self,
        duration: float,
        fs: float,
        respiratory_rate: float,
        physiology: Optional[RespiratoryPhysiology] = None,
    ) -> Tuple[np.ndarray, np.ndarray]:
        """
        Generate a synthetic respiratory signal.

        Returns
        -------
        t : np.ndarray, shape (n,)
            Time vector in seconds.
        signal : np.ndarray, shape (n,)
            Lung volume in liters.
        """
        phys = (physiology or RespiratoryPhysiology())._to_c()
        n = self.signal_length(duration, fs)
        t_buf   = np.empty(n, dtype=np.float64)
        sig_buf = np.empty(n, dtype=np.float64)
        ret = self._lib.gmp_generate_respiratory_signal(
            c_double(duration), c_double(fs), c_double(respiratory_rate),
            ctypes.byref(phys),
            t_buf.ctypes.data_as(POINTER(c_double)),
            sig_buf.ctypes.data_as(POINTER(c_double)),
            c_int(n),
        )
        self._check(ret, "gmp_generate_respiratory_signal")
        return t_buf, sig_buf

    def generate_cardiac_signals(
        self,
        duration: float,
        fs: float,
        heart_rate: float,
        physiology: Optional[CardiacPhysiology] = None,
    ) -> Tuple[np.ndarray, np.ndarray, np.ndarray, np.ndarray, np.ndarray]:
        """
        Generate cardiac chamber volume signals.

        Returns
        -------
        t, lv, rv, la, ra : np.ndarray, each shape (n,)
            Time (s) and chamber volumes (mL) for LV, RV, LA, RA.
        """
        phys = (physiology or CardiacPhysiology())._to_c()
        n = self.signal_length(duration, fs)
        bufs = [np.empty(n, dtype=np.float64) for _ in range(5)]
        ptrs = [b.ctypes.data_as(POINTER(c_double)) for b in bufs]
        ret = self._lib.gmp_generate_cardiac_signals(
            c_double(duration), c_double(fs), c_double(heart_rate),
            ctypes.byref(phys),
            *ptrs, c_int(n),
        )
        self._check(ret, "gmp_generate_cardiac_signals")
        return tuple(bufs)  # type: ignore[return-value]

    # ------------------------------------------------------------------
    # Phantoms
    #
    # With a mask in place of the intensities, the result has the dtype bool.
    # ------------------------------------------------------------------

    def create_shepp_logan_phantom_3d(
        self,
        nx: int,
        ny: int,
        nz: int,
        intensities: Union[SheppLoganIntensities, SheppLoganMask, None] = None,
    ) -> np.ndarray:
        """Create a 3-D Shepp-Logan phantom or mask.  Returns array of shape (nx, ny, nz)."""
        ti = (intensities or SheppLoganIntensities.ct_default())._to_c()
        return self._create(
            "shepp_logan", "3d", (nx, ny, nz), ti,
            nx, ny, nz,
        )

    def create_shepp_logan_phantom_2d(
        self,
        nx: int,
        ny: int,
        axis: int = AXIS_AXIAL,
        slice_position: float = 0.0,
        intensities: Union[SheppLoganIntensities, SheppLoganMask, None] = None,
    ) -> np.ndarray:
        """Create a 2-D Shepp-Logan slice or its mask.  Returns array of shape (nx, ny)."""
        ti = (intensities or SheppLoganIntensities.ct_default())._to_c()
        return self._create(
            "shepp_logan", "2d", (nx, ny), ti,
            nx, ny, axis, slice_position,
        )

    def create_tubes_phantom_3d(
        self,
        nx: int,
        ny: int,
        nz: int,
        geometry: Optional[TubesGeometry] = None,
        intensities: Union[TubesIntensities, TubesMask, None] = None,
    ) -> np.ndarray:
        """Create a 3-D tubes phantom or mask.  Returns array of shape (nx, ny, nz)."""
        tg = (geometry or TubesGeometry())._to_c()
        ti, _ti_arr = (intensities or TubesIntensities())._to_c()
        return self._create(
            "tubes", "3d", (nx, ny, nz), ti,
            nx, ny, nz, ctypes.byref(tg),
        )

    def create_tubes_phantom_2d(
        self,
        nx: int,
        ny: int,
        axis: int = AXIS_AXIAL,
        slice_position: float = 0.0,
        geometry: Optional[TubesGeometry] = None,
        intensities: Union[TubesIntensities, TubesMask, None] = None,
    ) -> np.ndarray:
        """Create a 2-D tubes phantom slice or its mask.  Returns array of shape (nx, ny)."""
        tg = (geometry or TubesGeometry())._to_c()
        ti, _ti_arr = (intensities or TubesIntensities())._to_c()
        return self._create(
            "tubes", "2d", (nx, ny), ti,
            nx, ny, axis, slice_position, ctypes.byref(tg),
        )

    def create_torso_phantom_3d(
        self,
        nx: int,
        ny: int,
        nz: int,
        resp_signal: Optional[np.ndarray] = None,
        cardiac_lv: Optional[np.ndarray] = None,
        cardiac_rv: Optional[np.ndarray] = None,
        cardiac_la: Optional[np.ndarray] = None,
        cardiac_ra: Optional[np.ndarray] = None,
        intensities: Union[TorsoIntensities, TorsoMask, None] = None,
    ) -> np.ndarray:
        """
        Create a 3-D (or 4-D) torso phantom or mask.

        If resp_signal / cardiac_* are provided, the output has shape
        (nx, ny, nz, n_frames), also for a single frame; otherwise (nx, ny, nz).
        """
        ti = (intensities or TorsoIntensities())._to_c()
        nf, frames, signal_ptrs = self._signal_args(resp_signal, cardiac_lv, cardiac_rv, cardiac_la, cardiac_ra)
        return self._create(
            "torso", "3d", (nx, ny, nz) + frames, ti,
            nx, ny, nz, nf, *signal_ptrs,
        )

    def create_torso_phantom_2d(
        self,
        nx: int,
        ny: int,
        axis: int = AXIS_AXIAL,
        slice_position: float = 0.0,
        resp_signal: Optional[np.ndarray] = None,
        cardiac_lv: Optional[np.ndarray] = None,
        cardiac_rv: Optional[np.ndarray] = None,
        cardiac_la: Optional[np.ndarray] = None,
        cardiac_ra: Optional[np.ndarray] = None,
        intensities: Union[TorsoIntensities, TorsoMask, None] = None,
    ) -> np.ndarray:
        """
        Create a 2-D torso phantom slice (or 3-D with time), or its mask.

        If resp_signal / cardiac_* are provided, the output has shape
        (nx, ny, n_frames), also for a single frame; otherwise (nx, ny).
        """
        ti = (intensities or TorsoIntensities())._to_c()
        nf, frames, signal_ptrs = self._signal_args(resp_signal, cardiac_lv, cardiac_rv, cardiac_la, cardiac_ra)
        return self._create(
            "torso", "2d", (nx, ny) + frames, ti,
            nx, ny, axis, slice_position, nf, *signal_ptrs,
        )
