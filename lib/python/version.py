"""Version of the Python package, which hatchling reads.

It is the version of the Julia package. The tag v2.0.0+1 is for a release of the Python package without a new
version of the Julia package, and gives the version 2.0.0.post1.
"""

import os
import re
from pathlib import Path


def _version() -> str:
    project = (Path(__file__).parent / "../../Project.toml").read_text(encoding="utf-8")
    version = re.search(r'^version = "(.+)"$', project, re.MULTILINE)[1]
    post = re.fullmatch(rf"refs/tags/v{re.escape(version)}\+(\d+)", os.environ.get("GITHUB_REF", ""))
    return f"{version}.post{post[1]}" if post else version


__version__ = _version()
