"""Join per-target observations; keep absent denominators distinct from zero."""

import csv
import json
import sqlite3
from collections import Counter, defaultdict

from scipy.stats import spearmanr

from .evidence import load, save


def table(db, name, rows):
    keys = list(dict.fromkeys(k for r in rows for k in r))
    db.execute(f'DROP TABLE IF EXISTS "{name}"')
    db.execute(f'CREATE TABLE "{name}" (' + ",".join('"' + k + '"' for k in keys) + ")")
    db.executemany(
        f'INSERT INTO "{name}" VALUES (' + ",".join("?" for k in keys) + ")",
        ([r.get(k) for k in keys] for r in rows),
    )
    return keys


def flat(f, rows, keys):
    with f.open("w", encoding="utf-8-sig", newline="") as out:
        w = csv.writer(out)
        w.writerow(keys)
        for r in rows:
            vals = [r.get(k) for k in keys]
            w.writerow(
                [
                    "'" + v
                    if isinstance(v, str)
                    and v.lstrip().startswith(("=", "+", "-", "@"))
                    else v
                    for v in vals
                ]
            )


def daily(rank):
    pool = [
        r
        for r in rank
        if r["downloads"] >= 300
        and r["ms"] <= 30000
        and r["peak"] is not None
        and r["peak"] <= 300 * 2**20
        and (r["tests"] or 0) > 0
    ]
    taken = {}
    org = Counter()

    def add(k, n, eligible):
        for r in pool:
            if n and r["module"] not in taken and org[r["owner"]] < 7 and eligible(r):
                taken[r["module"]] = k
                org[r["owner"]] += 1
                n -= 1

    def ok(r):
        return r["outcome"] == "passed"

    for owner in ["moonbitlang", "moonbit-community"]:
        add(owner, 5, lambda r: ok(r) and r["owner"] == owner)
    add("ranking", 8, ok)
    for k in ["tools", "deps", "tests", "impl"]:
        prev = pool
        pool = sorted(pool, key=lambda r: -(r.get(k) or 0))
        add(k, 2, lambda r: ok(r) and r.get(k))
        pool = prev
    add("failure", 4, lambda r: r["outcome"] == "test_failure")
    add("fill", 30 - len(taken), ok)
    return taken


def run(a):
    d = a.out / "data"
    rows = load(d / "targets.json")
    graphs = list(map(json.loads, (d / "graphs.jsonl").open()))
    details = list(map(json.loads, (d / "details.jsonl").open()))
    scans = list(map(json.loads, (d / "scans.jsonl").open()))
    sources = load(d / "archives.json")
    attempts = load(d / "attempts.json")
    original = {x["module"]: x["outcome"] for x in attempts if not x["final"]}
    edges = []
    cmds = []
    imports = []
    locks = []
    findings = []
    versions = defaultdict(Counter)
    diag = Counter()
    tasks = Counter()
    for r, g, x, s, origin in zip(rows, graphs, details, scans, sources, strict=True):
        i = r["id"]
        assert i == g["id"] == x["id"] == s["id"]
        r.update(
            scan=s["status"],
            origin=origin,
            initial=original.get(r["module"], r["outcome"]),
        )
        if r["scan"] == "ok":
            assert r["checksum"] == s["checksum"]
            r.update(s["counts"])
            r.update({"lex_" + k: v for k, v in s["features"].items()})
            r.update(
                declared=len(s["declared_candidates"]),
                core=len(s["core_imports"]),
                calls=sum(s["core_calls"].values()),
                test_ratio=r["test_lines"] / r["impl"] if r["impl"] else None,
            )
        r["imports"] = len(g["imports"]) if "imports" in g else None
        for k, v in g["dependencies"].items():
            versions[k][v] += 1
            locks.append(
                dict(
                    id=i,
                    dependency=k,
                    version=v,
                    declared=s.get("declared_candidates", {}).get(k),
                    direct=k in g["direct"] if "direct" in g else None,
                )
            )
        for symptom, n in x["symptoms"].items():
            findings.append(dict(id=i, symptom=symptom, occurrences=n))
        for src, dest, kind in g.get("edges", []):
            edges.append(dict(id=i, caller=src, dependency=dest, kind=str(kind)))
        for src, dest, kinds in g.get("imports", []):
            imports.append(dict(id=i, caller=src, package=dest, kinds=",".join(kinds)))
        for c in x["commands"]:
            cmds.append(
                dict(
                    zip(
                        "id num stage step exe ms exit bytes truncated".split(), [i, *c]
                    )
                )
            )
        diag.update(x["codes"])
        tasks.update(
            {
                k: 1
                for k, _, _, _ in x["tasks"]
                if k and not k.startswith(r["name"] + "/") and k != r["name"]
            }
        )
        r["slow_build"] = (
            round(r["build_ms"] * 1000 / r["impl"], 2)
            if r.get("impl", 0) >= 100 and r["build"] == "passed"
            else None
        )
        r["budget_ms"] = min(1000, r["ms"] * 0.1)
    rank = sorted(
        [x for x in rows if x["downloads"] is not None], key=lambda x: x["rank"]
    )
    total = sum(r["downloads"] for r in rank)
    chosen = daily(rank)
    for r in rows:
        r["daily"] = chosen.get(r["module"])
    save(d / "daily.json", list(chosen))
    summary = {}
    for key, group in [
        ("daily", [x for x in rows if x["daily"]]),
        ("top50", rank[:50]),
        *(
            (f"ge{t}", [x for x in rank if x["downloads"] >= t])
            for t in (1000, 300, 70)
        ),
        ("all", rows),
    ]:
        summary[key] = dict(
            n=len(group),
            share=sum(r["downloads"] or 0 for r in group) / total,
            ms=sum(r["ms"] for r in group),
            passed=sum(r["outcome"] == "passed" for r in group),
        )
    corr = {}
    for x, y in [
        ("downloads", "recent"),
        ("downloads", "age_days"),
        ("impl", "build_ms"),
        ("impl", "peak"),
        ("test_lines", "tests"),
        ("tests", "test_ms"),
        ("deps", "install_ms"),
        ("zip_bytes", "install_ms"),
        ("deps", "build_ms"),
        ("test_lines", "test_delta"),
    ]:
        pairs = [
            (r[x], r[y])
            for r in rows
            if r.get(x) is not None
            and r.get(y) is not None
            and (not y.startswith("build") or r["build"] == "passed")
            and (not y.startswith("test_") or r["test"] == "passed")
            and (y != "install_ms" or r["install"] == "passed")
        ]
        corr[x + "/" + y] = [len(pairs), float(spearmanr(*zip(*pairs)).statistic)]
    budget = {}
    for pct in [1, 5, 10, 20]:
        values = [min(r["ms"] * pct / 100, 1000) for r in rows]
        budget[pct] = [
            round(sum(values)),
            sum(v >= 300 for v in values),
            sum(r.get("scan_ms", 1e9) <= v for r, v in zip(rows, values)),
        ]
    site = a.root / "site/reports/2026-12-21T162644656Z-allcakes"
    logs = list((site / "logs").glob("*.log"))
    pub = sum(f.stat().st_size for f in logs) if logs else None
    if logs:
        # Associate by the exported target's path, not its renumbered site ID.
        by_name = {r["module"]: r for r in rows}
        for r in rows:
            r["published_logs"] = 0
        seen = set()

        def attachments(v):
            if isinstance(v, list):
                for part in v:
                    yield from attachments(part)
            elif isinstance(v, str) and v.startswith("logs/"):
                yield v

        known = {str(p.relative_to(site)): p.stat().st_size for p in logs}
        for part in (site / "details").glob("*.json"):
            for item in load(part):
                for key in attachments(item["stages"]):
                    if key in known and key not in seen:
                        by_name[item["path"]]["published_logs"] += known[key]
                        seen.add(key)
        assert seen == known.keys()
    stats = dict(
        groups=summary,
        correlations=corr,
        budget=budget,
        diagnostics=diag.most_common(30),
        published_logs=pub,
        task_packages=tasks.most_common(30),
        versions=versions,
    )
    save(d / "stats.json", stats)
    quality = {k: sum(x.get(k) is not None for x in rows) for k in set().union(*rows)}
    save(a.out / "diagnostics/coverage.json", quality)
    save(
        a.out / "diagnostics/gaps.json",
        [
            {
                k: r.get(k)
                for k in (
                    "module",
                    "scan",
                    "skipped",
                    "absent_streams",
                    "bad_graphs",
                    "truncated",
                    "graph",
                    "tests",
                    "downloads",
                )
            }
            for r in rows
            if r["scan"] != "ok"
            or r.get("skipped")
            or r["absent_streams"]
            or r["truncated"]
            or r["bad_graphs"]
            or any(r[k] is None for k in ("graph", "tests", "downloads"))
        ],
    )
    save(d / "modules.json", rows)
    with sqlite3.connect(d / "allcakes.sqlite") as db:
        keys = table(db, "modules", rows)
        for k, items in [
            ("locks", locks),
            ("symptoms", findings),
            ("edges", edges),
            ("imports", imports),
            ("commands", cmds),
            ("attempts", attempts),
        ]:
            table(db, k, items)
    flat(d / "modules.csv", rows, keys)
    flat(
        d / "daily.csv",
        [r for r in rows if r["daily"]],
        ["module", "daily", "downloads", "ms", "peak", "tests", "deps", "outcome"],
    )
    print(summary, corr, budget)
