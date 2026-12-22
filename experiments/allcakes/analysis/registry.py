"""Use only the pinned Git tree. Downloads are per name, releases per version."""

import csv
import json
import subprocess
from datetime import UTC, datetime

from .evidence import load, save


def histories(root):
    git = ["git", "--git-dir=" + str(root / "snapshot/index.git")]
    tree = (root / "snapshot/index.sha").read_text().strip()
    entries = subprocess.check_output([*git, "ls-tree", "-r", tree]).splitlines()
    ids = [entry.split()[2] for entry in entries if entry.endswith(b".index")]
    result = {}
    with subprocess.Popen(
        [*git, "cat-file", "--batch"], stdin=subprocess.PIPE, stdout=subprocess.PIPE
    ) as p:
        for sha in ids:
            p.stdin.write(sha + b"\n")
            p.stdin.flush()
            size = int(p.stdout.readline().split()[2])
            for line in p.stdout.read(size).splitlines():
                x = json.loads(line)
                result.setdefault(x["name"], {})[x["version"]] = x
            p.stdout.read(1)
        p.stdin.close()
        if p.wait():
            raise ValueError("Incomplete Git snapshot")
    return result


def run(a):
    data = a.out / "data"
    rows = load(data / "evidence.json")
    with (a.snapshot / "snapshot/downloads.csv").open() as f:
        rank = {x["module"]: x for x in csv.DictReader(f)}
    history = histories(a.snapshot)
    date = datetime.fromtimestamp(
        int(load(data / "environment.json")["started_ms"]) / 1000, UTC
    )
    for r in rows:
        name = r["name"]
        z = rank.get(name)
        h = history.get(name, {})
        m = h.get(r["version"], {})

        def age(x):
            return (date - datetime.fromisoformat(x["created_at"])).days

        r.update(
            downloads=int(z["downloads_7d"]) if z else None,
            rank=int(z["rank"]) if z else None,
            license=m.get("license") or "unknown",
            published=m.get("created_at"),
            releases=len(h),
            age_days=age(m) if m.get("created_at") else None,
            recent=sum(0 <= age(x) < 90 for x in h.values() if x.get("created_at")),
            index_match=m.get("checksum") == r["checksum"],
        )
    assert all(
        x["downloads"] == y["downloads"] and x["module"] == y["module"]
        for x, y in zip(rows, load(a.snapshot / "metrics.json"), strict=True)
    )
    save(data / "registry.json", rows)
    print(
        sum(x["downloads"] is not None for x in rows),
        sum(x["downloads"] or 0 for x in rows),
        sum(x["index_match"] for x in rows),
    )
