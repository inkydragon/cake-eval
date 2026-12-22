"""Verify exact locked archives. Never refresh the evaluator's shared cache."""

import concurrent.futures
import hashlib
import re
import subprocess
from urllib.parse import quote

from .evidence import load, save

CAP = 32 * 1024**2


def valid(f, h):
    return (
        not f.is_symlink()
        and f.is_file()
        and f.stat().st_size <= CAP
        and hashlib.sha256(f.read_bytes()).hexdigest() == h
    )


def obtain(a, r):
    h = r["checksum"]
    name = r["name"]
    ver = r["version"]
    if (
        not re.fullmatch("[0-9a-f]{64}", h)
        or not re.fullmatch(r"[\w.-]+/[\w.-]+@[\w.+-]+", name + "@" + ver, re.ASCII)
        or any(x in [".", ".."] for x in name.split("/"))
    ):
        return "invalid_lock"
    fn = h + ".zip"
    copy = a.out / "archives" / fn
    for where, path in [("cache", a.cache / fn), ("supplement", copy)]:
        if valid(path, h):
            return where
    if not a.fetch:
        return "unverified" if (a.cache / fn).exists() or copy.exists() else "missing"
    part = copy.with_suffix(".part")
    part.unlink(missing_ok=True)
    try:
        code = subprocess.run(
            [
                "curl",
                "-qfsSL",
                "--retry",
                "2",
                "--max-time",
                "30",
                "--proto",
                "=https",
                "--max-filesize",
                str(CAP),
                "-o",
                part,
                f"https://download.mooncakes.io/user/{name}/{quote(ver)}.zip",
            ]
        ).returncode
        if code:
            return "oversize" if code == 63 else f"curl_{code}"
        if not valid(part, h):
            return "checksum"
        part.replace(copy)
        return "supplement"
    finally:
        part.unlink(missing_ok=True)


def run(a):
    data = a.out / "data"
    rows = load(data / "targets.json")
    with concurrent.futures.ThreadPoolExecutor(2) as pool:
        status = list(pool.map(lambda r: obtain(a, r), rows))
    save(data / "archives.json", status)
    save(
        a.out / "diagnostics/archives.json",
        {
            r["module"]: s
            for r, s in zip(rows, status)
            if s not in ("cache", "supplement")
        },
    )
    from collections import Counter

    print(Counter(status))
    scan_all(a)


def scan_all(a):
    import json
    from pathlib import Path

    data = a.out / "data"
    rows = load(data / "targets.json")
    status = load(data / "archives.json")
    script = Path(__file__).with_name("source.py")
    output = data / "scans.jsonl"
    key = hashlib.sha256(script.read_bytes()).hexdigest()
    prev = {}
    if output.exists():
        for line in output.read_text().splitlines():
            x = json.loads(line)
            if x.get("scanner") == key and x["status"] == "ok":
                prev[x["checksum"]] = x
    jobs = []
    results = {}
    for r, s in zip(rows, status, strict=True):
        h = r["checksum"]
        i = r["id"]
        if s not in ("cache", "supplement"):
            results[i] = dict(id=i, status=s)
            continue
        if h in prev:
            results[i] = dict(prev[h], id=i)
            continue
        jobs.append(json.dumps([i, "/" + s + "/" + h + ".zip", h]))
    cmd = [
        "bwrap",
        "--unshare-all",
        "--die-with-parent",
        "--disable-userns",
        "--unshare-user",
        "--clearenv",
        "--ro-bind",
        "/usr",
        "/usr",
        "--symlink",
        "usr/lib",
        "/lib",
        "--symlink",
        "usr/lib64",
        "/lib64",
        "--ro-bind",
        str(a.cache.resolve()),
        "/cache",
        "--ro-bind",
        str((a.out / "archives").resolve()),
        "/supplement",
        "--ro-bind",
        str(script.resolve()),
        "/read.py",
        "--",
        "/usr/bin/prlimit",
        "--as=805306368",
        "--nofile=64",
        "--cpu=900",
        "--",
        "/usr/bin/python3",
        "-IB",
        "/read.py",
    ]

    def worker(chunk):
        text = subprocess.run(
            cmd, input="\n".join(chunk), text=True, stdout=subprocess.PIPE, check=True
        ).stdout
        for line in text.splitlines():
            x = json.loads(line)
            i = x["id"]
            results[i] = dict(x, scanner=key, checksum=rows[i]["checksum"])

    with concurrent.futures.ThreadPoolExecutor(6) as pool:
        list(pool.map(worker, [jobs[i::6] for i in range(min(6, len(jobs)))]))
    with output.open("w") as out:
        for r, s in zip(rows, status):
            x = results[r["id"]]
            if x["status"] == "ok":
                x["counts"]["zip_bytes"] = (
                    (
                        (a.cache if s == "cache" else a.out / "archives")
                        / (r["checksum"] + ".zip")
                    )
                    .stat()
                    .st_size
                )
            print(json.dumps(x), file=out)
    from collections import Counter

    print(Counter(x["status"] for x in results.values()))
