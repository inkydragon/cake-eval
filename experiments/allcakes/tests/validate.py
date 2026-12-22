"""Cross-check joins and dashboard serialization against the historical evidence."""

import csv
import json
import random
import sqlite3
from pathlib import Path

root = Path(__file__).resolve().parents[3] / "run"
snap = root / "allcakes-20261222-002555-iwzI"
out = root / "allcakes-analysis"


def get(f):
    return json.loads(f.read_bytes())


a = get(out / "data/modules.json")
b = get(snap / "report/results.json")["packages"]
c = get(snap / "metrics.json")
d = get(out / "dashboard/index.json")
e = get(out / "dashboard/metrics.json")
with (out / "data/modules.csv").open(encoding="utf-8-sig") as f:
    csvrows = list(csv.DictReader(f))
assert len(a) == len(b) == len(csvrows) == 4461
assert sum(r["outcome"] == "passed" for r in a) == 2164
assert sum(r["downloads"] is not None for r in a) == 4389
assert sum(r["tests"] or 0 for r in a) == 367677
assert sum(r["downloads"] or 0 for r in a) == 775323
assert sum(r["events"] != r["commands"] for r in a) == 0
for i, (r, m, h) in enumerate(zip(a, b, c, strict=True)):
    assert r["module"] == m["path"] == h["module"] == csvrows[i]["module"]
    assert r["tests"] == m.get("tests", {}).get("total")
    assert r["peak"] == m.get("disk_peak_bytes")
    assert r["ms"] == h["ms"]
    assert r["outcome"] == m["outcome"]
    assert r["scan"] != "ok" or r["test_lines"] == r["white"] + r["black"]
    for s in m["stages"]:
        k = s["name"]
        assert r[k + "_ms"] == s["record"].get("elapsed_ms")
        assert (r[k + "_logs"] or 0) == h[k + "_logs"]
        assert r[k + "_delta"] == h[k + "_delta"]
    for pack in (d, e):
        for k, v in zip(pack["keys"], pack["rows"][i], strict=True):
            if k != "depends":
                assert r.get(k) == v
for i in random.Random(20261222).sample(range(len(a)), 50):
    chunk = get(out / f"dashboard/chunk-{i // 40}.json")[i % 40]
    assert chunk["target"] == a[i]
    assert chunk["evidence"]["id"] == i == chunk["graph"]["id"]
    assert int(csvrows[i]["ms"]) == a[i]["ms"]
with sqlite3.connect(f"file:{out}/data/allcakes.sqlite?mode=ro", uri=True) as db:
    assert db.execute("select count(*) from attempts where final").fetchone()[0] == len(
        a
    )
    assert db.execute("select count(*) from commands").fetchone()[0] == sum(
        r["commands"] for r in a
    )
print("Verified 4461 targets and 50 detail samples")
