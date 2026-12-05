#!/usr/bin/env python3
"""Receive a Git archive for the group site, keeping live CMS files separate."""

import fcntl
import hashlib
import re
import subprocess
import sys
import tarfile
import tempfile
from pathlib import Path, PurePosixPath

SITE = Path("/srv/pochtinormalnye-site")
PRESERVE = {"cms-config.php", "cms-data", "cms-backups", "uploads", ".git", ".github"}
MAX_BYTES = 192 * 1024 * 1024

def unpack(source, destination):
    size = 0
    count = 0
    with tarfile.open(fileobj=source, mode="r|") as archive:
        for member in archive:
            count += 1
            path = PurePosixPath(member.name)
            if count > 20_000 or not path.parts or path.is_absolute() or ".." in path.parts:
                raise ValueError("Invalid archive path or record count")
            if not (member.isdir() or member.isfile()):
                raise ValueError("The archive contains a non-file entry")
            size += member.size
            if size > MAX_BYTES:
                raise ValueError("Archive is too large")
            if path.parts[0] not in PRESERVE:
                archive.extract(member, destination, filter="data")
        revision = archive.pax_headers.get("comment", "")
    if not re.fullmatch(r"[a-f0-9]{40}", revision):
        raise ValueError("Expected the Git archive revision")
    if not (destination / "index.html").is_file() or not (destination / "admin/index.php").is_file():
        raise ValueError("Required website entry points are missing")
    return revision

def receive(source, archive):
    header = source.readline(100)
    match = re.fullmatch(rb"([0-9a-f]{64}) ([1-9][0-9]{0,8})\n", header)
    if not match:
        raise ValueError("Invalid archive header")
    expected = match[1].decode("ascii")
    remaining = int(match[2])
    if remaining > MAX_BYTES + 32 * 1024 * 1024:
        raise ValueError("Archive transfer is too large")
    digest = hashlib.sha256()
    with archive.open("wb") as saved:
        while remaining:
            chunk = source.read(min(remaining, 1024 * 1024))
            if not chunk:
                raise ValueError("Incomplete archive transfer")
            digest.update(chunk)
            saved.write(chunk)
            remaining -= len(chunk)
    if digest.hexdigest() != expected or source.read(1):
        raise ValueError("Incorrect archive transfer")


def deploy():
    if len(sys.argv) != 1 or SITE.is_symlink() or not (SITE / "cms-data").is_dir():
        raise ValueError("Unexpected deployment destination")
    with tempfile.TemporaryDirectory(prefix="pochtinormalnye-deploy-") as directory:
        workspace = Path(directory)
        archive = workspace / "site.tar"
        source = workspace / "site"
        source.mkdir()
        receive(sys.stdin.buffer, archive)
        with archive.open("rb") as stream:
            revision = unpack(stream, source)
        with open("/run/lock/deploy-pochtinormalnye-site.lock", "w") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            current = subprocess.check_output(
                ["/usr/bin/git", "ls-remote", "https://github.com/khomutik/ouraagroup.git", "refs/heads/main"],
                text=True, timeout=15,
            ).split()
            if current != [revision, "refs/heads/main"]:
                raise ValueError("Deployment does not match the current main branch")
            subprocess.run(
                ["/usr/bin/rsync", "--recursive", "--times", "--delay-updates",
                 *("--exclude=/" + name for name in sorted(PRESERVE)),
                 str(source) + "/", str(SITE) + "/"],
                check=True,
            )
    print(f"AA_PN deployed {revision}; CMS data and uploads preserved.")

if __name__ == "__main__":
    deploy()
