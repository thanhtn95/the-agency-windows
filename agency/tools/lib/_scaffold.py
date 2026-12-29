#!/usr/bin/env python3
"""_scaffold.py - the work behind service-add and ui-add.

What Problem: both tools were TypeScript that needed tsx and js-yaml, which the
framework does not install, and looked for starter packs in a folder that was
renamed. Neither could run.

How & Why: same checks, same starter packs, standard library only. This file
validates, picks a port, runs the pack's install.sh, then registers the result.
Text that ends up in generated code is checked first, so it cannot break out of a
string or a shell heredoc.
"""

import argparse
import json
import pathlib
import re
import shutil
import subprocess
import sys

PACKS = pathlib.Path(__file__).resolve().parents[2] / "templates" / "starter-packs"
KEBAB = re.compile(r"[a-z][a-z0-9]*(-[a-z0-9]+)*")
RESERVED = set("backend gateway dns secrets db test tests node_modules dist build src lib tools apps claude agency".split())
FRONTEND_PORTS = range(4100, 4200)
ROUTES = ["GET /greet", "GET /build-info", "POST /register-build"]


def fail(message):
    print(f"[{TOOL}] ERROR: {message}", file=sys.stderr)
    sys.exit(2)


def read(path):
    return path.read_text(encoding="utf-8")


def write(path, text):
    path.write_text(text, encoding="utf-8", newline="\n")


def check(args, root):
    for label, value in (("Name", args.name), ("--type", args.type)):
        if len(value) > 32 or not KEBAB.fullmatch(value):
            fail(f'{label} must be kebab-case (like "my-app") and at most 32 characters. Got: "{value}"')
    if args.name in RESERVED:
        fail(f'Name "{args.name}" is reserved')
    if not KEBAB.fullmatch(args.workstream) or not (root / "agency/workstreams" / args.workstream).is_dir():
        fail(f'Workstream "{args.workstream}" not found in agency/workstreams/. Create it first with /workstream-create')
    if not (PACKS / args.type / "install.sh").is_file():
        packs = ", ".join(sorted(p.name for p in PACKS.glob("*") if p.is_dir())) or "none"
        fail(f'Starter pack "{args.type}" not found in {PACKS}. Available: {packs}')


def install(args, root, extra):
    # Python on Windows would otherwise prefer System32's bash, which is WSL
    command = [shutil.which("bash") or "bash", (PACKS / args.type / "install.sh").as_posix(),
               "--name", args.name, "--repo-root", root.as_posix(), *extra]
    if args.dry_run:
        command.append("--dry-run")
    if subprocess.run(command).returncode != 0:
        fail(f"The {args.type} starter pack failed")


# --- service-add ---------------------------------------------------------------

def quoted(value):
    """A single-quoted TypeScript string."""
    return "'" + json.dumps(value, ensure_ascii=False)[1:-1].replace('\\"', '"').replace("'", "\\'") + "'"


def register(text, name, pascal, description, owner):
    """Add the import and the PROTOTYPE_REGISTRY entry."""
    opening = re.search(r"export\s+const\s+PROTOTYPE_REGISTRY[^=]*=\s*\[", text)
    closing = None
    depth = 1
    for i in range(opening.end() if opening else len(text), len(text)):
        depth += {"[": 1, "]": -1}.get(text[i], 0)
        if depth == 0:
            closing = i
            break
    if closing is None:
        fail("Could not find the PROTOTYPE_REGISTRY array in prototype.registry.ts")

    entry = "\n".join([
        "  {",
        f"    name: {quoted(name)},",
        f"    module: {pascal}Module,",
        f"    routes: [{', '.join(map(quoted, ROUTES))}],",
        f"    description: {quoted(description or name + ' prototype')},",
        f"    owner: {quoted(owner or 'TODO')},",
        "  },",
    ])
    before = text[:closing].rstrip()
    if not before.endswith(("[", ",")):
        before += ","
    text = f"{before}\n{entry}\n{text[closing:]}"

    line = f"import {{ {pascal}Module }} from './{name}/{name}.module';"
    imports = list(re.finditer(r"^import[^;]*;", text[:opening.start()], re.M))
    at = imports[-1].end() if imports else 0
    return text[:at] + "\n" + line + text[at:] if imports else f"{line}\n{text}"


def service_add(args, root):
    for label, value in (("--description", args.description), ("--owner", args.owner)):
        if len(value) > 200 or re.search(r"[`$\\\r\n]|\*/", value):
            fail(f'{label} must be one line of at most 200 characters, without `, $, \\ or "*/"')

    prototypes = root / "apps/backend/src/prototype"
    registry = prototypes / "prototype.registry.ts"
    if not registry.is_file():
        fail("This tool adds a module to an existing NestJS backend, and there is none here: "
             "apps/backend/src/prototype/prototype.registry.ts was not found")
    if (prototypes / args.name).exists():
        fail(f'Service "{args.name}" already exists at apps/backend/src/prototype/{args.name}/')
    text = read(registry)
    if re.search(rf"name:\s*['\"]{args.name}['\"]", text):
        fail(f'The registry already has an entry named "{args.name}" but its folder is missing. Fix that by hand')

    pascal = "".join(part.capitalize() for part in args.name.split("-"))
    updated = register(text, args.name, pascal, args.description, args.owner)  # may fail: do it before writing files
    extra = ["--pascal-name", pascal]
    if args.description:
        extra += ["--description", args.description]
    if args.owner:
        extra += ["--owner", args.owner]
    install(args, root, extra)
    if args.dry_run:
        print(f"[dry-run] would register {args.name} in prototype.registry.ts")
        return
    write(registry, updated)
    print(f"""Added {args.name} and registered it in prototype.registry.ts

Next steps:
  1. Rebuild the backend: pnpm --filter backend build
  2. Run its tests:       pnpm --filter backend test {args.name}""")


# --- ui-add --------------------------------------------------------------------

def used_ports(root):
    ports = set()
    for name in ("docker-compose.dev.yml", "docker-compose.yml"):
        if (root / name).is_file():
            text = read(root / name)
            ports.update(re.findall(r"\$\{[A-Z0-9_]+:-(\d{2,5})\}\s*:\s*\d", text))
            ports.update(re.findall(r"(?:^|\s-\s|[\"'])(\d{2,5})\s*:\s*\d{1,5}(?=[\"'\s]|$)", text, re.M))
    for package in root.glob("apps/*/package.json"):
        ports.update(re.findall(r"(?:--port|\s-p)\s+(\d{2,5})", read(package)))
    return {int(p) for p in ports}


def add_to_topology(text, name):
    """Add the service at the end of the services: section."""
    entry = (f"  {name}:\n    type: frontend\n    build: apps/{name}\n    wires_from:\n      - backend\n"
             '    env:\n      NEXT_PUBLIC_API_URL: "{{backend.outputs.url}}"\n')
    section = re.search(r"^services:[ \t]*(#.*)?\n", text, re.M)
    if not section:
        fail("agency/config/topology.yaml has no services: section")
    following = re.compile(r"^[^\s#]", re.M).search(text, section.end())
    end = following.start() if following else len(text)
    body = text[section.end():end]
    if re.search(rf"^  {name}:", body, re.M):
        fail(f'"{name}" is already in agency/config/topology.yaml')
    rest = "\n" + text[end:] if following else ""
    return text[:section.end()] + (body.rstrip() + "\n\n" if body.strip() else "") + entry + rest


def ui_add(args, root):
    if (root / "apps" / args.name).exists():
        fail(f'"{args.name}" already exists at apps/{args.name}/')
    base_path = args.base_path or f"/{args.name}"
    if not re.fullmatch(r"(/[A-Za-z0-9_.-]+)+", base_path):
        fail(f'--base-path must look like /my-app. Got: "{base_path}"')

    taken = used_ports(root)
    port = args.port or next((p for p in FRONTEND_PORTS if p not in taken), None)
    if port is None:
        fail("No free port left between 4100 and 4199")
    if port in taken or not 1 <= port <= 65535:
        fail(f"Port {port} is already in use or not valid")

    topology = root / "agency/config/topology.yaml"
    updated = add_to_topology(read(topology) if topology.is_file() else "services:\n", args.name)
    install(args, root, ["--port", str(port), "--base-path", base_path])
    if args.dry_run:
        print(f"[dry-run] would add {args.name} to agency/config/topology.yaml")
        return
    topology.parent.mkdir(parents=True, exist_ok=True)
    write(topology, updated)
    print(f"""Added {args.name} on port {port} and listed it in agency/config/topology.yaml

Next steps:
  1. Install: pnpm install   (pnpm-workspace.yaml must include "apps/*")
  2. Run:     pnpm --filter {args.name} dev
  3. Open:    http://localhost:{port}{base_path}""")


TOOL = sys.argv[1]
parser = argparse.ArgumentParser(prog=TOOL, description={
    "service-add": "Add a NestJS prototype module to an existing backend (apps/backend).",
    "ui-add": "Add a Next.js app under apps/.",
}[TOOL])
parser.add_argument("name", help="kebab-case name, at most 32 characters")
parser.add_argument("--workstream", required=True, help="existing workstream (agency/workstreams/<name>/)")
parser.add_argument("--type", default={"service-add": "nestjs-prototype", "ui-add": "nextjs-app"}[TOOL],
                    help="starter pack [default: %(default)s]")
if TOOL == "service-add":
    parser.add_argument("--description", default="", help="shown in the code and the registry")
    parser.add_argument("--owner", default="", help="owner shown in the registry")
else:
    parser.add_argument("--port", type=int, help="[default: next free in 4100-4199]")
    parser.add_argument("--base-path", help="Next.js basePath [default: /<name>]")
parser.add_argument("--dry-run", action="store_true", help="show what would be written")
arguments = parser.parse_args(sys.argv[2:])

git = subprocess.run(["git", "rev-parse", "--show-toplevel"], capture_output=True, text=True)
project = pathlib.Path(git.stdout.strip()) if git.returncode == 0 else pathlib.Path.cwd()
check(arguments, project)
sys.stdout.reconfigure(line_buffering=True)  # keep order with the pack's own output
(service_add if TOOL == "service-add" else ui_add)(arguments, project)
