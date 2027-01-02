"""
hatch_build.py — custom Hatchling build hook for binary wheel creation.

When the environment variable GMP_LIB_DIR is set (or lib/build/ contains the
library), this hook:
  1. Copies the directory of the library into src/geometric_medical_phantoms/lib/.
  2. Removes the copies of libraries that differ only in their name.
  3. Copies the licenses of the libraries.
  4. Marks the wheel as platform-specific (tag py3-none-<platform>).

Without GMP_LIB_DIR the hook is a no-op and a pure-Python sdist / wheel is
produced instead (for platforms without a binary wheel).
"""

from __future__ import annotations

import hashlib
import os
import platform
import re
import shutil
import subprocess
import sys
from pathlib import Path

from hatchling.builders.hooks.plugin.interface import BuildHookInterface
from packaging.tags import sys_tags


class CustomBuildHook(BuildHookInterface):
    PLUGIN_NAME = "custom"

    def initialize(self, version: str, build_data: dict) -> None:
        if self.target_name != "wheel":
            return

        lib_dir = self._find_lib_dir()
        if lib_dir is None:
            # No binary available — build a pure-Python stub wheel.
            return

        # Copy the entire lib directory (libgeomphantoms + Julia runtime) into
        # the package so it is self-contained inside the installed wheel. The library
        # finds the Julia runtime in $ORIGIN/../lib, so the directory must be named lib.
        dest = Path(self.root) / "src" / "geometric_medical_phantoms" / "lib"
        if dest.exists():
            shutil.rmtree(dest)
        shutil.copytree(lib_dir, dest)
        if platform.system() == "Darwin":
            _use_one_julia_runtime(dest / _lib_name())
        _remove_copies(dest)
        shutil.copytree(Path(lib_dir).parent / "licenses", dest / "licenses")

        # The lib/ directory is inside the declared package
        # (src/geometric_medical_phantoms/), so Hatchling picks it up
        # automatically via packages = ["src/geometric_medical_phantoms"].
        # We only need to mark the wheel as platform-specific.
        build_data["pure_python"] = False
        # The wrapper uses only ctypes, so the wheel works with every Python 3 on this platform.
        target = os.environ.get("MACOSX_DEPLOYMENT_TARGET")
        if platform.system() == "Darwin" and target:
            platform_tag = f"macosx_{target.replace('.', '_')}_{platform.machine()}"
        elif os.environ.get("AUDITWHEEL_PLAT"):
            # Set in the manylinux containers, for example to manylinux_2_28_x86_64
            platform_tag = os.environ["AUDITWHEEL_PLAT"]
        else:
            platform_tag = next(
                t.platform for t in sys_tags() if not t.platform.startswith(("manylinux", "musllinux"))
            )
        build_data["tag"] = f"py3-none-{platform_tag}"

    def finalize(self, version: str, build_data: dict, artifact_path: str) -> None:
        # Clean up the temporary lib/ copy so it doesn't linger in the source tree.
        dest = Path(self.root) / "src" / "geometric_medical_phantoms" / "lib"
        if dest.exists():
            shutil.rmtree(dest)

    # ------------------------------------------------------------------
    def _find_lib_dir(self) -> Path | None:
        """Return the directory that contains the compiled library."""
        # 1. Explicit override via environment variable.
        env = os.environ.get("GMP_LIB_DIR", "")
        if env and Path(env).is_dir():
            return Path(env)

        # 2. Default: lib/build/lib/, or lib/build/bin/ on Windows.
        lib_dir = Path(__file__).parent.parent / "build" / ("bin" if platform.system() == "Windows" else "lib")
        if (lib_dir / _lib_name()).exists():
            return lib_dir
        return None


def _lib_name() -> str:
    system = platform.system()
    if system == "Darwin":
        return "libgeomphantoms.dylib"
    if system == "Windows":
        return "geomphantoms.dll"
    return "libgeomphantoms.so"


def _remove_copies(directory: Path) -> None:
    """Keep only the names of each library that other libraries use.

    The Julia runtime has links such as libz.so -> libz.so.1 -> libz.so.1.3.2. A wheel cannot contain links,
    so each of them would be a separate copy of the library.
    """
    copies: dict[str, list[Path]] = {}
    for path in sorted(p for p in directory.rglob("*") if p.is_file()):
        copies.setdefault(hashlib.sha256(path.read_bytes()).hexdigest(), []).append(path)
    contents = {key: paths[0].read_bytes() for key, paths in copies.items()}
    for key, paths in copies.items():
        if len(paths) == 1:
            continue
        others = [content for other, content in contents.items() if other != key]
        used = [p for p in paths if any(_contains_name(content, p.name) for content in others)]
        for path in set(paths) - set(used or paths[:1]):
            path.unlink()


def _contains_name(content: bytes, name: str) -> bool:
    """Whether a file name is in the content, but not as a part of a longer name."""
    pattern = rb"(?<![\w.+-])" + re.escape(name.encode()) + rb"(?![\w.+-])"
    return re.search(pattern, content) is not None


def _use_one_julia_runtime(library: Path) -> None:
    """Make the library load the Julia runtime by the file name that libjulia uses.

    The library and libjulia use different names, which are links to the same file.
    A wheel cannot contain links, so the names become separate files, and macOS would
    load the runtime twice.
    """
    runtimes = [f.name for f in (library.parent / "julia").glob("libjulia-internal.*.dylib")]
    # The name with the major and minor version, such as libjulia-internal.1.12.dylib
    name = min(runtimes, key=len)
    subprocess.run(
        ["install_name_tool", "-change", "@rpath/libjulia-internal.dylib", f"@rpath/{name}", str(library)], check=True
    )
    subprocess.run(["codesign", "--force", "--sign", "-", str(library)], check=True)
    loaded = subprocess.run(["otool", "-L", str(library)], check=True, capture_output=True, text=True).stdout
    if f"@rpath/{name}" not in loaded:
        raise RuntimeError(f"{library.name} does not load {name}:\n{loaded}")
