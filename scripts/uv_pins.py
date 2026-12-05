# /// script
# requires-python = ">=3.13"
# dependencies = ["packaging>=25.0"]
# ///
"""Check or rewrite the uv version that the template pins in two places.

Usage: uv run scripts/uv_pins.py check|pin

The uv-pre-commit hook writes ``uv.lock`` and the ``uv_build`` backend consumes
it, so the hook's uv release must fall inside the ``uv_build`` range. The range
is the whole minor, ``>=X.Y.0,<X.(Y+1).0``: an ``X.Y.0`` floor is almost always
older than the generated project's one-week ``exclude-newer`` cutoff, so a
project can move its hook to any uv in that minor, including the one installed
locally, without touching the floor. The generated project's ``just bump``
writes the same shape.

``check`` fails if the two disagree; CI and ``just release`` run it. ``pin``
runs after ``pre-commit autoupdate``, which jumps to the newest uv, possibly
hours old: it pins the hook to the newest release past the cutoff instead, and
sets the range to match.
"""

import json
import re
import sys
import urllib.request
from datetime import UTC, datetime, timedelta
from pathlib import Path

from packaging.version import InvalidVersion, Version

ROOT = Path(__file__).resolve().parent.parent
PRE_COMMIT_CONFIG = ROOT / "template/.pre-commit-config.yaml.jinja"
PYPROJECT = ROOT / "template/pyproject.toml.jinja"

# The rev line belonging to the uv-pre-commit repo specifically, tolerating the
# comment lines between `repo:` and `rev:`. Group 1 is everything up to the
# version, so a substitution can keep it and replace only the version.
HOOK_REV = re.compile(
    r"(repo:\s*https://github\.com/astral-sh/uv-pre-commit\s*\n"
    r"(?:\s*#.*\n)*"
    r"\s*rev:\s*)v?(\d+\.\d+\.\d+)"
)
UV_BUILD = re.compile(r"uv_build>=(\d+\.\d+\.\d+),<(\d+\.\d+\.\d+)")


def range_for(version):
    """The ``uv_build`` bounds paired with ``version``: its whole minor."""
    v = Version(version)
    return f"{v.major}.{v.minor}.0", f"{v.major}.{v.minor + 1}.0"


def search(pattern, path):
    match = pattern.search(path.read_text())
    if match is None:
        sys.exit(f"error: no match for {pattern.pattern!r} in {path.name}")
    return match


def substitute(pattern, replacement, path):
    text, count = pattern.subn(replacement, path.read_text())
    if count != 1:
        sys.exit(f"error: expected 1 match in {path.name}, found {count}")
    path.write_text(text)


def newest_allowed(days=7):
    """The newest uv-build release at least ``days`` old, and the newest overall.

    The generated project sets ``exclude-newer = "1 week"``, and that applies to
    ``build-system.requires`` as well as the dependency groups. A ``uv_build``
    floor naming a release published inside that window makes every fresh
    ``uv sync`` fail until the cutoff catches up. Pinning the hook to a release
    at least that old guarantees its minor's ``.0``, the floor, is too.
    """
    url = "https://pypi.org/pypi/uv-build/json"
    with urllib.request.urlopen(url, timeout=30) as response:
        releases = json.load(response)["releases"]

    uploads = {}
    for version, files in releases.items():
        try:
            parsed = Version(version)
        except InvalidVersion:
            continue
        if files and not parsed.is_prerelease:
            uploads[parsed] = min(
                datetime.fromisoformat(f["upload_time_iso_8601"]) for f in files
            )

    cutoff = datetime.now(UTC) - timedelta(days=days)
    eligible = [v for v, uploaded in uploads.items() if uploaded <= cutoff]
    if not eligible:
        sys.exit(f"error: no uv-build release is more than {days} days old")
    return str(max(eligible)), str(max(uploads))


def check():
    hook = search(HOOK_REV, PRE_COMMIT_CONFIG)[2]
    bounds = search(UV_BUILD, PYPROJECT).groups()
    expected = range_for(hook)
    if bounds != expected:
        sys.exit(
            f"error: uv_build is >={bounds[0]},<{bounds[1]}, expected "
            f">={expected[0]},<{expected[1]}, the whole minor of the "
            f"uv-pre-commit rev {hook}; run `just bump`, or fix "
            "template/pyproject.toml.jinja by hand"
        )
    print(f"ok: uv {hook}, uv_build >={bounds[0]},<{bounds[1]}")


def pin():
    chosen, newest = newest_allowed()
    low, high = range_for(chosen)
    substitute(HOOK_REV, lambda m: m[1] + chosen, PRE_COMMIT_CONFIG)
    substitute(UV_BUILD, f"uv_build>={low},<{high}", PYPROJECT)
    print(f"uv pinned to {chosen}, uv_build >={low},<{high}")
    if newest != chosen:
        print(f"(uv {newest} exists but is newer than the one-week cutoff)")


if __name__ == "__main__":
    commands = {"check": check, "pin": pin}
    if len(sys.argv) != 2 or sys.argv[1] not in commands:
        sys.exit("usage: uv_pins.py check|pin")
    commands[sys.argv[1]]()
