"""Build the release zip for a tagged version.

    python tools/build_release.py 0.5.0

The zip is built from the git tag v<version>, never from the working folder, so
uncommitted edits (and the linked dev copy the game may be loading) can't end up in a
release. Output: dist/PaddlePages-<version>.zip with a single PaddlePages/ folder inside,
ready to unzip into Interface\\AddOns. The dev .toc is left out.
"""
import re
import subprocess
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DIST = ROOT / "dist"
DEV_TOC = "PaddlePagesDev.toc"


def git(*args):
    r = subprocess.run(["git", "-C", str(ROOT), *args], capture_output=True, text=True)
    if r.returncode != 0:
        sys.exit(f"git {' '.join(args)} failed:\n{r.stderr.strip()}")
    return r.stdout


def main():
    if len(sys.argv) != 2 or not re.fullmatch(r"\d+\.\d+\.\d+", sys.argv[1]):
        sys.exit("usage: python tools/build_release.py <version>   e.g. 0.5.0")
    version = sys.argv[1]
    tag = f"v{version}"
    git("rev-parse", "--verify", "--quiet", f"refs/tags/{tag}^{{commit}}")

    toc = git("show", f"{tag}:PaddlePages/PaddlePages.toc")
    m = re.search(r"^## Version: (\S+)", toc, re.M)
    if not m or m.group(1) != version:
        sys.exit(f"{tag} has '## Version: {m.group(1) if m else '?'}' in PaddlePages.toc, expected {version}")

    out = DIST / f"PaddlePages-{version}.zip"
    if out.exists():
        sys.exit(f"{out.name} already exists. A released zip is never rebuilt: delete it first only if it was never published.")
    DIST.mkdir(exist_ok=True)
    git("archive", "--format=zip", "--prefix=PaddlePages/", "-o", str(out),
        f"{tag}:PaddlePages", f":(exclude){DEV_TOC}")

    names = zipfile.ZipFile(out).namelist()
    files = [n for n in names if not n.endswith("/")]
    problems = []
    if f"PaddlePages/{DEV_TOC}" in names:
        problems.append("dev .toc is in the zip")
    for need in ("PaddlePages/PaddlePages.toc", "PaddlePages/PaddlePages.lua", "PaddlePages/LICENSE"):
        if need not in names:
            problems.append(f"{need} is missing")
    if any(not n.startswith("PaddlePages/") for n in names):
        problems.append("something sits outside the PaddlePages/ folder")
    if problems:
        out.unlink()
        sys.exit("zip rejected: " + "; ".join(problems))

    commit = git("rev-parse", "--short", f"{tag}^{{commit}}").strip()
    print(f"built {out.relative_to(ROOT)} from {tag} ({commit})")
    for n in files:
        print("  " + n)


if __name__ == "__main__":
    main()
