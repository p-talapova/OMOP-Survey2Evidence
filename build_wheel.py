"""Build the dependency-free survey2evidence wheel offline with Python 3.10+.

Run python build_wheel.py from the project root.
No installation, network access, source execution or working-directory change.
"""

from __future__ import annotations

import base64
import csv
from email.parser import BytesParser
import hashlib
import io
from pathlib import Path
import stat
from tempfile import TemporaryDirectory
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

NAME = "survey2evidence"
VERSION = "0.3.0a2"
TAG = "py3-none-any"
INFO = f"{NAME}-{VERSION}.dist-info"
FILENAME = f"{NAME}-{VERSION}-{TAG}.whl"
WORK = Path(__file__).resolve().parent
ROOT = WORK
PACKAGE = ROOT / NAME
DIST = WORK / "dist"
SKIP_DIRS = {
    "__pycache__", "__macosx", "node_modules", "venv", "cache", "caches",
    "dist", "build", "result", "results", "outputs", "output", "tmp",
    "temp", "temporary", "logs", "log", "checkpoints", "pgdata",
}
SKIP_FILES = {
    "thumbs.db", "desktop.ini", "package-lock.json", "npm-shrinkwrap.json",
    "pnpm-lock.yaml", "lockfile", "lock", "pipfile.lock", "renv.lock",
}
SKIP_SUFFIXES = (
    ".pyc", ".pyo", ".pyd", ".so", ".dll", ".exe", ".dylib", ".whl",
    ".log", ".tmp", ".temp", ".swp", ".swo", ".bak", ".old", ".orig",
    ".pid", ".lock", ".lockfile", ".lck", ".part", ".partial", ".cache",
    ".rdata", ".rhistory", ".renviron", ".key", ".pem", "~",
)


def require(condition: bool, message: str) -> None:
    if not condition:
        raise ValueError(message)


def check_path(path: Path) -> None:
    """Refuse symlinks, junctions, devices and paths outside the build tree."""
    st = path.lstat()
    reparse = getattr(st, "st_file_attributes", 0) & stat.FILE_ATTRIBUTE_REPARSE_POINT
    require(not reparse and not stat.S_ISLNK(st.st_mode), f"Unexpected link: {path}")
    require(stat.S_ISREG(st.st_mode) or stat.S_ISDIR(st.st_mode), f"Special file: {path}")
    require(path.resolve(strict=True).is_relative_to(WORK), f"Outside workspace: {path}")


def source_files(directory: Path):
    """Include all Python modules and the study resource subtree only."""
    for child in sorted(directory.iterdir(), key=lambda p: p.name):
        name = child.name.casefold()
        if name.startswith((".", "~", "#")) or name.endswith(SKIP_SUFFIXES):
            continue
        if name in SKIP_DIRS or name in SKIP_FILES or name.endswith(".egg-info"):
            continue
        require(not any(c in child.name for c in "\\:\n\r"), f"Unsafe name: {child}")
        check_path(child)
        if child.is_dir():
            yield from source_files(child)
        elif child.suffix == ".py" or child.is_relative_to(PACKAGE / "study"):
            require(child.resolve().is_relative_to(PACKAGE), f"Outside package: {child}")
            yield child


def digest(content: bytes) -> str:
    value = base64.urlsafe_b64encode(hashlib.sha256(content).digest())
    return "sha256=" + value.rstrip(b"=").decode("ascii")


def metadata() -> dict[str, bytes]:
    readme = ROOT / "README.md"
    check_path(readme)
    text = readme.read_text(encoding="utf-8-sig").strip()
    require(bool(text), "Expected a nonempty README.md")
    license_file = ROOT / "LICENSE"
    check_path(license_file)
    return {
        f"{INFO}/LICENSE": license_file.read_bytes(),
        f"{INFO}/METADATA": (
            "Metadata-Version: 2.1\n"
            f"Name: {NAME}\nVersion: {VERSION}\n"
            "Summary: Questionnaire and survey analysis for OMOP CDM studies\n"
            "License: Apache-2.0\n"
            "Project-URL: Demo, https://p-talapova.github.io/OMOP-Survey2Evidence/\n"
            "Project-URL: Source, https://github.com/p-talapova/OMOP-Survey2Evidence\n"
            "Requires-Python: >=3.10\nDescription-Content-Type: text/markdown\n\n"
            f"{text}\n"
        ).encode("utf-8"),
        f"{INFO}/WHEEL": (
            "Wheel-Version: 1.0\nGenerator: survey2evidence-stdlib\n"
            f"Root-Is-Purelib: true\nTag: {TAG}\n"
        ).encode("ascii"),
        f"{INFO}/entry_points.txt": (
            f"[console_scripts]\n{NAME} = {NAME}.__main__:main\n"
        ).encode("ascii"),
    }


def build(path: Path) -> None:
    files = sorted(source_files(PACKAGE), key=lambda p: p.as_posix())
    require(PACKAGE / "__main__.py" in files, "Missing package __main__.py")
    require(any(p.is_relative_to(PACKAGE / "study") for p in files), "Missing study resources")
    records = io.StringIO(newline="")
    rows = csv.writer(records, lineterminator="\n")
    record_name = f"{INFO}/RECORD"
    with ZipFile(path, "w") as wheel:
        def add(name: str, content: bytes) -> None:
            entry = ZipInfo(name, date_time=(1980, 1, 1, 0, 0, 0))
            entry.create_system = 3
            entry.external_attr = (stat.S_IFREG | 0o644) << 16
            wheel.writestr(entry, content, compress_type=ZIP_DEFLATED, compresslevel=9)
            if name != record_name:
                rows.writerow([name, digest(content), len(content)])

        for file in files:
            add(file.relative_to(ROOT).as_posix(), file.read_bytes())
        for name, content in metadata().items():
            add(name, content)
        rows.writerow([record_name, "", ""])
        add(record_name, records.getvalue().encode("utf-8"))


def verify(path: Path) -> None:
    """Read back every entry and verify paths, sizes, hashes and core metadata."""
    with ZipFile(path) as wheel:
        names = wheel.namelist()
        require(len(names) == len(set(n.casefold() for n in names)), "Duplicate wheel path")
        core = BytesParser().parsebytes(wheel.read(f"{INFO}/METADATA"))
        require(core["Name"] == NAME and core["Version"] == VERSION, "Metadata mismatch")
        require(core["Requires-Python"] == ">=3.10" and not core["Requires-Dist"],
                "Unexpected dependency metadata")
        record_name = f"{INFO}/RECORD"
        record = list(csv.reader(io.StringIO(wheel.read(record_name).decode("utf-8"))))
        require([r[0] for r in record] == names, "RECORD does not match archive members")
        require(record[-1] == [record_name, "", ""], "Invalid RECORD self-entry")
        for name, checksum, size in record[:-1]:
            content = wheel.read(name)
            require(checksum == digest(content) and size == str(len(content)),
                    f"Failed integrity check for {name}")


def main() -> None:
    check_path(ROOT)
    check_path(PACKAGE)
    DIST.mkdir(exist_ok=True)
    check_path(DIST)
    dest = DIST / FILENAME
    with TemporaryDirectory(dir=DIST) as tmp:
        wheel = Path(tmp) / FILENAME
        build(wheel)
        verify(wheel)
        wheel.replace(dest)
    print(dest)
    print(f"SHA256 {hashlib.sha256(dest.read_bytes()).hexdigest()}")


if __name__ == "__main__":
    main()
