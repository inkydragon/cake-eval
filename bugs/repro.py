"""Run one frozen AllCakes case in a fresh, networkless tmpfs."""

import argparse
import datetime
import hashlib
import json
import re
import shlex
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent
home = Path(shutil.which("moon")).resolve().parents[1]
TARGETS = ("wasm-gc", "wasm", "js", "native", "llvm")
CASES = sorted(p.parent.name for p in ROOT.glob("*/input.json"))
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("case", choices=CASES)
parser.add_argument("target", nargs="?", default="all", choices=(*TARGETS, "all"))
parser.add_argument(
    "mode",
    nargs="?",
    help="case name, original (requires cached archives), or all",
)
parser.add_argument(
    "--release", action="store_true", help="use release mode for standalone probes"
)
opts = parser.parse_args()
case = opts.case
dest = ROOT / case
meta = json.loads((dest / "input.json").read_text())
probes = meta.get("probes", {})
modes = tuple(probes) + (("original",) if "selected" in meta else ())
if opts.mode is None:
    opts.mode = meta.get("default_mode", "all")
if opts.mode not in (*modes, "all"):
    parser.error(f"invalid mode for {case}: choose from {modes} or all")


def output(*cmd):
    return subprocess.check_output(cmd, text=True).strip()


def run(target, mode):
    out = dest / "logs" / target
    if opts.release:
        out = out / "release"
    out.mkdir(parents=True, exist_ok=True)
    versions = [
        datetime.datetime.now(datetime.timezone.utc).isoformat(),
        output("uname", "-srmo"),
        output("moon", "version", "--all"),
        output("bwrap", "--version"),
        "core "
        + next(
            line
            for line in (home / "lib/core/moon.mod").read_text().splitlines()
            if line.startswith("version")
        ),
    ]
    args = [
        "timeout",
        "-k",
        "5s",
        "300s",
        "prlimit",
        "--cpu=300",
        "--fsize=322122547",
        "--core=0",
        "--nofile=512",
        "--",
        "bwrap",
        "--unshare-all",
        "--unshare-user",
        "--disable-userns",
        "--die-with-parent",
        "--new-session",
        "--clearenv",
        "--ro-bind",
        "/usr",
        "/usr",
        "--symlink",
        "usr/bin",
        "/bin",
        "--symlink",
        "usr/lib",
        "/lib",
        "--symlink",
        "usr/lib64",
        "/lib64",
        "--dev",
        "/dev",
        "--proc",
        "/proc",
        "--ro-bind",
        str(home / "bin"),
        "/moon/bin",
        "--ro-bind",
        str(home / "lib"),
        "/moon/lib",
        "--setenv",
        "MOON_HOME",
        "/moon",
        "--setenv",
        "HOME",
        "/tmp",
        "--setenv",
        "PATH",
        "/moon/bin:/tools:/usr/bin",
        "--setenv",
        "LANG",
        "C.UTF-8",
        "--setenv",
        "NO_COLOR",
        "1",
    ]
    versions.append(f"target={target} mode={mode}")
    if target == "js" and (node := shutil.which("node")):
        args += ["--ro-bind", str(Path(node).resolve()), "/tools/node"]
        versions.append("node " + output(node, "--version"))
    if target in ("native", "llvm"):
        args += ["--ro-bind", str(home / "include"), "/moon/include"]
        for tool in ("cc", "clang"):
            if Path("/usr/bin", tool).exists():
                versions.append(output("/usr/bin/" + tool, "--version").splitlines()[0])
    for loc in ("/tmp", "/work"):
        args += ["--size", "536870912", "--tmpfs", loc]
    lines = ["set -eu", "cd /work"]
    names = []
    standalone = mode != "original" and probes[mode].get("standalone", False)
    modules = [] if standalone else [meta["selected"], *meta["dependencies"]]
    for i, mod in enumerate(modules):
        h = mod["checksum"]
        if not re.fullmatch("[a-f0-9]{64}", h):
            raise ValueError("Invalid archive checksum")
        f = ROOT.parent / "_build/modules" / (h + ".zip")
        if not f.is_file():
            sys.exit(f"Missing archive {f}")
        if hashlib.sha256(f.read_bytes()).hexdigest() != h:
            raise ValueError(f)
        args += ["--ro-bind", str(f), f"/src/{i}.zip"]
        names.append(f"m{i}")
        lines.append(f"unzip -qo /src/{i}.zip -d m{i}")
        versions.append(f"{mod['name']}@{mod['version']} sha256:{h}")
    if names:
        lines += ["echo 'members = " + json.dumps(names) + "' > moon.work", "cd m0"]
    if mode == "original":
        for stage in ("build", "test"):
            cmd = meta[stage].copy()
            cmd[cmd.index("--target") + 1] = target
            lines.append(shlex.join(cmd))
    else:
        source = dest / (mode + ".mbt")
        args += ["--ro-bind", str(source), "/case.mbt"]
        versions.append(
            f"{source.name} sha256:{hashlib.sha256(source.read_bytes()).hexdigest()}"
        )
        lines.append("cat /case.mbt")
        if standalone:
            release = " --release" if opts.release else ""
            lines += [
                f"echo 'name = \"repro/{mode}\"' > moon.mod",
                "touch moon.pkg",
                f"cp /case.mbt {shlex.quote(mode)}.mbt",
                f"moon test --target {target} --frozen{release}",
            ]
        else:
            path = shlex.quote(probes[mode]["append"])
            test = shlex.quote(probes[mode]["filter"])
            lines += [
                f"echo >> {path}",
                f"cat /case.mbt >> {path}",
                f"moon test {path} --filter {test} --frozen --target {target} --output-json",
            ]
    args += ["--", "sh", "-exc", "\n".join(lines)]
    with (out / (mode + ".log")).open("wb") as log:
        log.write(("\n".join(versions) + "\n" + shlex.join(args) + "\n").encode())
        log.flush()
        code = subprocess.run(
            args,
            check=False,
            stdin=subprocess.DEVNULL,
            stdout=log,
            stderr=subprocess.STDOUT,
        ).returncode
        log.write(f"\nexit={code}\n".encode())
    print(case, target, mode, code, out / (mode + ".log"), flush=True)
    return code


targets = TARGETS if opts.target == "all" else (opts.target,)
modes = modes if opts.mode == "all" else (opts.mode,)
if opts.release and any(not probes.get(m, {}).get("standalone") for m in modes):
    parser.error("--release requires a standalone probe")
codes = [run(t, m) for t in targets for m in modes]
sys.exit(next((code for code in codes if code), 0))
