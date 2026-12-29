#!/usr/bin/env python3
"""Local-only subset of rsync, used by lib/_rsync where rsync is not installed.

Supports: -r -l -p -t -a -v -n --dry-run --delete --itemize-changes and
--exclude=PATTERN, for one local source and one local destination. Unknown
options are an error, so a caller can never silently lose a protection it asked
for. Semantics follow rsync(1):

* "src/" copies the contents of src; a file is skipped when size and mtime match.
* Excluded paths are neither copied nor deleted.
* --delete only looks inside directories that exist in the source, runs after
  copying, and is skipped entirely if any error occurred.

Links and Windows junctions in the destination are never followed.
"""

import argparse
import os
import re
import shutil
import stat
import sys
import tempfile
from pathlib import Path

errors = 0


def fail(message: str) -> None:
    global errors
    errors += 1
    print(f"sync_tree: {message}", file=sys.stderr)


def glob_to_regex(pattern: str) -> str:
    """rsync wildcards: * and ? stop at "/", ** does not."""
    out, i = "", 0
    while i < len(pattern):
        char = pattern[i]
        if pattern.startswith("**", i):
            out, i = out + ".*", i + 2
            continue
        if char == "*":
            out += "[^/]*"
        elif char == "?":
            out += "[^/]"
        elif char == "[" and (end := pattern.find("]", i + 2)) != -1:
            body = pattern[i + 1 : end].replace("\\", r"\\")
            if body[0] in "!^":
                body = "^" + body[1:]
            out, i = out + f"[{body}]", end + 1
            continue
        elif char == "\\" and i + 1 < len(pattern):
            i += 1
            out += re.escape(pattern[i])
        else:
            out += re.escape(char)
        i += 1
    return out


class Exclude:
    def __init__(self, pattern: str) -> None:
        if not pattern.strip("/"):
            sys.exit(f"sync_tree: unsupported exclude pattern: {pattern!r}")
        self.dir_only = pattern.endswith("/")
        body = pattern.rstrip("/")
        # "dir/***" means the directory and everything in it. Excluding the
        # directory already covers its contents.
        if body.endswith("/***"):
            body = body[: -len("/***")]
        anchored = body.startswith("/")
        body = body.lstrip("/")
        self.whole_path = anchored or "/" in body or "**" in body
        prefix = "" if anchored or not self.whole_path else "(?:.*/)?"
        self.regex = re.compile(prefix + glob_to_regex(body), re.DOTALL)

    def matches(self, rel: str, is_dir: bool) -> bool:
        if self.dir_only and not is_dir:
            return False
        subject = rel if self.whole_path else rel.rsplit("/", 1)[-1]
        return self.regex.fullmatch(subject) is not None


def is_link(path: Path) -> bool:
    return path.is_symlink() or path.is_junction()


def is_real_dir(path: Path) -> bool:
    return path.is_dir() and not is_link(path)


def replace(temp: str, dst: Path) -> None:
    """os.replace that also works on a script that is currently running.

    Windows refuses to overwrite an open file but does allow renaming it, and
    `agency update` replaces the very scripts that are running it.
    """
    try:
        os.replace(temp, dst)
        return
    except PermissionError:
        if os.name != "nt" or not dst.is_file():
            raise
    aside = f"{temp}.old"
    os.rename(dst, aside)
    try:
        os.replace(temp, dst)
    except OSError:
        os.rename(aside, dst)
        raise
    os.unlink(aside)


class Sync:
    def __init__(self, args: argparse.Namespace) -> None:
        self.dry_run = args.dry_run
        self.itemize = args.itemize_changes
        self.verbose = args.verbose
        self.delete = args.delete
        self.excludes = [Exclude(p) for p in args.exclude]

    def excluded(self, rel: str, is_dir: bool) -> bool:
        return any(e.matches(rel, is_dir) for e in self.excludes)

    def report(self, code: str, rel: str) -> None:
        if self.itemize:
            print(f"{code} {rel}")
        elif self.verbose:
            print(f"deleting {rel}" if code.startswith("*") else rel)

    def copy_file(self, src: Path, dst: Path, rel: str) -> None:
        info = src.stat()
        code = ">f+++++++++"
        if os.path.lexists(dst):
            if is_real_dir(dst):
                fail(f"{rel}: destination is a directory, source is a file")
                return
            old = dst.lstat()
            size_differs = old.st_size != info.st_size
            time_differs = int(old.st_mtime) != int(info.st_mtime)
            if is_link(dst):
                code = ">fc........"
            elif not size_differs and not time_differs:
                return
            else:
                code = f">f.{'s' if size_differs else '.'}{'t' if time_differs else '.'}......"
        self.report(code, rel)
        if self.dry_run:
            return
        # Write beside the target and swap, so an interrupted run never leaves
        # a half-written file.
        handle, temp = tempfile.mkstemp(prefix=".sync-", dir=dst.parent)
        os.close(handle)
        try:
            shutil.copy2(src, temp)
            if dst.exists() and not os.access(dst, os.W_OK):
                os.chmod(dst, stat.S_IWRITE | stat.S_IREAD)
            replace(temp, dst)
        except OSError:
            Path(temp).unlink(missing_ok=True)
            raise

    def copy_link(self, src: Path, dst: Path, rel: str) -> None:
        target = os.readlink(src)
        if is_link(dst) and os.readlink(dst) == target:
            return
        if is_real_dir(dst):
            fail(f"{rel}: destination is a directory, source is a link")
            return
        self.report("cL+++++++++", rel)
        if self.dry_run:
            return
        # Create first: on Windows this can be refused, and the existing file
        # must survive that.
        temp = dst.with_name(f".sync-link-{os.getpid()}")
        os.symlink(target, temp, target_is_directory=src.is_dir())
        os.replace(temp, dst)

    def copy_dir(self, src: Path, dst: Path, prefix: str) -> None:
        for entry in sorted(src.iterdir()):
            rel = prefix + entry.name
            entry_is_dir = is_real_dir(entry)
            if self.excluded(rel, entry_is_dir):
                continue
            target = dst / entry.name
            try:
                if is_link(entry):
                    self.copy_link(entry, target, rel)
                elif entry_is_dir:
                    if os.path.lexists(target) and not is_real_dir(target):
                        fail(f"{rel}: source is a directory, destination is not")
                        continue
                    if not target.exists():
                        self.report("cd+++++++++", rel + "/")
                        if not self.dry_run:
                            target.mkdir()
                    self.copy_dir(entry, target, rel + "/")
                elif entry.is_file():
                    self.copy_file(entry, target, rel)
                else:
                    fail(f"{rel}: skipping special file")
            except OSError as error:
                fail(f"{rel}: {error}")

    def delete_extra(self, src: Path, dst: Path, prefix: str) -> None:
        if not is_real_dir(dst):
            return
        for entry in sorted(dst.iterdir(), reverse=True):
            rel = prefix + entry.name
            entry_is_dir = is_real_dir(entry)
            if self.excluded(rel, entry_is_dir):
                continue
            if not os.path.lexists(src / entry.name):
                self.remove(entry, rel, entry_is_dir)
            elif entry_is_dir and is_real_dir(src / entry.name):
                self.delete_extra(src / entry.name, entry, rel + "/")

    def remove(self, path: Path, rel: str, is_dir: bool) -> bool:
        """Delete path, keeping any directory that holds something excluded."""
        try:
            if is_dir:
                emptied = True
                for child in sorted(path.iterdir(), reverse=True):
                    child_rel = f"{rel}/{child.name}"
                    child_is_dir = is_real_dir(child)
                    if self.excluded(child_rel, child_is_dir):
                        emptied = False
                    elif not self.remove(child, child_rel, child_is_dir):
                        emptied = False
                if not emptied:
                    return False
                self.report("*deleting  ", rel + "/")
                if not self.dry_run:
                    path.rmdir()
            else:
                self.report("*deleting  ", rel)
                if not self.dry_run:
                    if path.is_junction():
                        path.rmdir()
                    else:
                        if not is_link(path) and not os.access(path, os.W_OK):
                            os.chmod(path, stat.S_IWRITE | stat.S_IREAD)
                        path.unlink()
            return True
        except OSError as error:
            fail(f"{rel}: {error}")
            return False


def main() -> int:
    if sys.version_info < (3, 12):
        sys.exit("sync_tree: Python 3.12+ required (framework floor is 3.13)")

    parser = argparse.ArgumentParser(prog="sync_tree", allow_abbrev=False)
    for flag in "rlpta":  # always on; accepted because callers pass them
        parser.add_argument(f"-{flag}", action="store_true")
    parser.add_argument("-v", "--verbose", action="store_true")
    parser.add_argument("-n", "--dry-run", action="store_true")
    parser.add_argument("--delete", action="store_true")
    parser.add_argument("--itemize-changes", action="store_true")
    parser.add_argument("--exclude", action="append", default=[])
    parser.add_argument("source")
    parser.add_argument("destination")
    args = parser.parse_args()

    if os.name == "nt":
        for value in (args.source, args.destination):
            if value.startswith("/"):
                sys.exit(f"sync_tree: not a Windows path (does it exist?): {value}")

    src, dst = Path(args.source), Path(args.destination)
    sync = Sync(args)

    if src.is_file():
        if args.delete:
            sys.exit("sync_tree: --delete needs a directory source")
        if dst.is_dir():
            dst = dst / src.name
        try:
            sync.copy_file(src, dst, src.name)
        except OSError as error:
            fail(str(error))
    elif src.is_dir():
        if not args.source.endswith(("/", "\\")):
            sys.exit("sync_tree: directory source must end with '/'")
        if not dst.is_dir():
            if not dst.parent.is_dir():
                sys.exit(f"sync_tree: no such directory: {dst.parent}")
            if not args.dry_run:
                dst.mkdir()
        try:
            sync.copy_dir(src, dst, "")
        except OSError as error:
            fail(str(error))
        if args.delete:
            if errors:
                fail("errors occurred -- skipping deletion")
            else:
                sync.delete_extra(src, dst, "")
    else:
        sys.exit(f"sync_tree: source not found: {src}")

    return 23 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
