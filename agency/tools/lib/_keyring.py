#!/usr/bin/env python3
"""_keyring.py - storage behind secret-keyring.

What Problem: the default secrets provider needed a server that was never
shipped, so /secret could not store anything on a fresh install.

How & Why: the operating system already protects secrets for the signed-in user,
so nothing here does its own encryption and there is no passphrase to keep:
  Windows  Data Protection API; the encrypted value is kept in the record file
  macOS    Keychain, through `security`
  Linux    Secret Service (GNOME Keyring, KWallet), through `secret-tool`

Usage: _keyring.py <store-dir> <project> set|get|list|delete [name]
`set` reads the value from stdin, so it never shows up in a process list.
"""

import base64
import datetime
import json
import os
import pathlib
import re
import subprocess
import sys


def fail(message):
    sys.exit(f"Error: {message}")


def dpapi(function, data):
    import ctypes
    from ctypes import wintypes

    class Blob(ctypes.Structure):
        _fields_ = [("size", wintypes.DWORD), ("data", ctypes.c_void_p)]

    buffer = ctypes.create_string_buffer(data, len(data))
    source, result = Blob(len(data), ctypes.addressof(buffer)), Blob()
    no_prompt = 0x1
    if not getattr(ctypes.windll.crypt32, function)(
        ctypes.byref(source), None, None, None, None, no_prompt, ctypes.byref(result)
    ):
        fail("Windows could not read or protect this secret (was it saved by another user?)")
    try:
        return ctypes.string_at(result.data, result.size)
    finally:
        ctypes.windll.kernel32.LocalFree(ctypes.c_void_p(result.data))


def run(command, stdin=None):
    try:
        done = subprocess.run(command, input=stdin, capture_output=True, text=True)
    except FileNotFoundError:
        fail(f"'{command[0]}' is not installed (on Linux: install libsecret-tools)")
    return done.stdout.strip() if done.returncode == 0 else None


# Keychain and Secret Service get base64, so line breaks survive the round trip.
def store(service, name, value):
    """Save the value; return what belongs in the record file."""
    if sys.platform == "win32":
        return {"data": base64.b64encode(dpapi("CryptProtectData", value)).decode()}
    text = base64.b64encode(value).decode()
    if sys.platform == "darwin":
        # -i reads the command from stdin
        run(["security", "-i"], f'add-generic-password -U -s "{service}" -a "{name}" -w "{text}"\n')
    else:
        run(["secret-tool", "store", "--label", f"{service} {name}", "service", service, "account", name], text)
    return {}


def fetch(service, name, record):
    if sys.platform == "win32":
        return dpapi("CryptUnprotectData", base64.b64decode(record["data"]))
    if sys.platform == "darwin":
        text = run(["security", "find-generic-password", "-s", service, "-a", name, "-w"])
    else:
        text = run(["secret-tool", "lookup", "service", service, "account", name])
    return base64.b64decode(text) if text else None


def forget(service, name):
    if sys.platform == "darwin":
        run(["security", "delete-generic-password", "-s", service, "-a", name])
    elif sys.platform != "win32":
        run(["secret-tool", "clear", "service", service, "account", name])


def main():
    root, project, command, *rest = sys.argv[1:]
    folder = pathlib.Path(root) / project
    service = f"agency-{project}"

    if command == "list":
        sys.stdout.reconfigure(newline="\n")  # no \r for scripts that read this on Windows
        records = [json.loads(p.read_text(encoding="utf-8")) for p in sorted(folder.glob("*.json"))]
        if rest == ["--json"]:
            print(json.dumps([{"name": r["name"], "updated": r["updated"]} for r in records]))
        elif not records:
            print("No secrets found")
        for r in records if rest != ["--json"] else []:
            print(f"{r['name']}  (updated {r['updated'][:10]})")
        return

    name = rest[0] if rest else ""
    if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9_.-]{0,99}", name):
        fail(f"Invalid secret name '{name}': use letters, numbers, dot, dash and underscore")
    path = folder / f"{name}.json"
    record = json.loads(path.read_text(encoding="utf-8")) if path.exists() else None
    if record and record["name"] != name:  # file names ignore case on Windows and macOS
        fail(f"A secret named '{record['name']}' already exists")

    if command == "set":
        value = sys.stdin.buffer.read()
        if not value:
            fail("The value is empty")
        saved = store(service, name, value)
        if fetch(service, name, saved) != value:
            fail("The system keyring did not save the value (is it locked or unavailable?)")
        saved |= {"name": name, "updated": datetime.datetime.now(datetime.timezone.utc).isoformat()}
        folder.mkdir(parents=True, exist_ok=True, mode=0o700)
        temp = path.with_suffix(f".{os.getpid()}.tmp")
        temp.write_text(json.dumps(saved), encoding="utf-8")
        temp.chmod(0o600)
        temp.replace(path)
        return

    if not record:
        fail(f"Secret not found: {name}")
    if command == "get":
        value = fetch(service, name, record)
        if value is None:
            fail(f"The system keyring did not return '{name}' (is it locked?)")
        sys.stdout.buffer.write(value + b"\n")
    elif command == "delete":
        forget(service, name)
        path.unlink()


main()
