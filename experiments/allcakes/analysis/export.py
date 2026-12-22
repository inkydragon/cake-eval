"""Export a stand-alone, local-only static site. No raw logs or executable inputs."""

import hashlib
import json
import shutil
import subprocess
import tarfile
from pathlib import Path

from .evidence import load, save

SHA = "e1b82487dd7f8d9f0438eec1f1433051148e0095ac7a15d4db890afda45cf610"


def vendor(a, site):
    tar = a.out / "echarts.tgz"
    if not tar.exists():
        subprocess.run(
            [
                "curl",
                "-qfsSL",
                "--proto",
                "=https",
                "--retry",
                "2",
                "-o",
                tar,
                "https://registry.npmjs.org/echarts/-/echarts-5.6.0.tgz",
            ],
            check=True,
        )
    if hashlib.sha256(tar.read_bytes()).hexdigest() != SHA:
        raise ValueError("ECharts 5.6.0 checksum")
    with tarfile.open(tar) as f:
        for k in ("dist/echarts.min.js", "LICENSE", "NOTICE"):
            (site / Path(k).name).write_bytes(f.extractfile("package/" + k).read())


def run(a):
    site = a.out / "dashboard"
    data = a.out / "data"
    shutil.copytree(
        Path(__file__).resolve().parents[1] / "dashboard", site, dirs_exist_ok=True
    )
    vendor(a, site)
    rows = load(data / "modules.json")
    graphs = [json.loads(line) for line in (data / "graphs.jsonl").open()]
    scans = [json.loads(line) for line in (data / "scans.jsonl").open()]
    details = [json.loads(line) for line in (data / "details.jsonl").open()]
    for i in range(0, len(rows), 40):
        save(
            site / f"chunk-{i // 40}.json",
            [
                dict(target=r, graph=g, scan=s, evidence=x)
                for r, g, s, x in zip(
                    rows[i : i + 40],
                    graphs[i : i + 40],
                    scans[i : i + 40],
                    details[i : i + 40],
                    strict=True,
                )
            ],
        )
    for r, g in zip(rows, graphs):
        r["depends"] = list(g["dependencies"])
    keys = sorted(set().union(*rows) - {"checksum", "published"})
    main = set(
        "id name module owner version outcome phase step reason downloads rank peak ms tests install_delta build_delta test_delta depends daily impl logs deps".split()
    ) | {k for k in keys if k.startswith("lex_")}
    for name, include in [("index", True), ("metrics", False)]:
        cols = [k for k in keys if (k in main) == include]
        save(
            site / (name + ".json"),
            dict(keys=cols, rows=[[r.get(k) for k in cols] for r in rows]),
        )
    save(site / "relations.json", [g["dependencies"] for g in graphs])
    save(
        site / "patterns.json",
        [
            dict(
                codes=list(t["codes"]),
                symptoms=list(t["symptoms"]),
                core=list(s.get("core_imports", {})),
                symbols=list(s.get("core_calls", {})),
                tasks=sorted(set(x[1] for x in t["tasks"])),
            )
            for t, s in zip(details, scans)
        ],
    )
    save(site / "summary.json", load(data / "stats.json"))
    print(site)
