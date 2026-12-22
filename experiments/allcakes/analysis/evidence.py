"""Read the historical analyzer's output without reclassifying it."""

import json
import re
from collections import Counter
from pathlib import Path


def load(path):
    return json.loads(path.read_bytes())


def save(path, obj):
    path.write_text(
        json.dumps(obj, ensure_ascii=False, allow_nan=False, separators=(",", ":"))
    )


def raw(root, source, index):
    return root / Path(source).parent / "report/raw/targets" / str(index)


def stages(p):
    r = dict(
        module=p["path"],
        name=p["name"],
        version=p["version"],
        owner=p["name"].split("/")[0],
        outcome=p["outcome"],
        peak=p.get("disk_peak_bytes"),
        ms=0,
        logs=0,
        phase=None,
        reason=None,
        step=None,
        actions=0,
    )
    tests = p.get("tests")
    for k in ("total", "passed", "failed", "skipped", "unsupported"):
        r["tests" if k == "total" else "cases_" + k] = (
            tests.get(k, 0) if tests else None
        )
    for s in p["stages"]:
        n = s["name"]
        v = s["record"]
        r[n] = s["status"]
        for f, k in [
            ("ms", "elapsed_ms"),
            ("disk", "disk_bytes"),
            ("delta", "disk_delta_bytes"),
        ]:
            r[n + "_" + f] = v.get(k)
        r["ms"] += v.get("elapsed_ms", 0)
        logs = [
            x["record"]["log_bytes"] for x in s["steps"] if "log_bytes" in x["record"]
        ]
        r[n + "_logs"] = sum(logs) if logs else v.get("log_bytes")
        r["logs"] += r[n + "_logs"] or 0
        for x in s["steps"]:
            r["actions"] += len(x["actions"])
            if n == "install":
                r["i_" + x["name"]] = x["record"].get("elapsed_ms")
        if s["status"] == "failed":
            x = next((x for x in s["steps"] if x["status"] == "failed"), {})
            why = x.get("reason") or s.get("reason") or {}
            r.update(
                phase=n,
                step=x.get("name", "-"),
                reason=why.get("code", p["outcome"]),
                subject=why.get("module_name"),
                reason_source=why.get("source", "outcome"),
            )
    return r


def commands(d, detail, r):
    obs = load(d / "complete.json")["observations"]
    cmd = []
    codes = Counter()
    artifacts = Counter()
    symptoms = Counter()
    paths = []
    intervals = {}
    for line in (d / "events.jsonl").read_text().splitlines():
        event = json.loads(line)
        if "command" in event and "time_ms" in event:
            intervals.setdefault(event["command"], {})[event["event"]] = int(
                event["time_ms"]
            )
    tasks = Counter()
    for s in detail["stages"]:
        for x in [s, *s["steps"]]:
            tasks.update(
                (v.get("package_name", ""), v["kind"], v["status"])
                for v in x["actions"]
            )
    ev = Counter(
        json.loads(x)["event"] for x in (d / "events.jsonl").read_text().splitlines()
    )
    r.update(truncated=0, output=0, cache_hits=0, absent_streams=0, archive_bytes=0)
    for o in obs:
        r["cache_hits"] += o.get("notes", "").count("verified cache ")
        for i in range(o["first"], o["end"]):
            f = d / "commands" / str(i)
            c = load(f.with_suffix(".json"))
            args = c["argv"]
            streams = [f.with_suffix("." + s) for s in ["stdout", "stderr", "tasks"]]
            size = sum(path.stat().st_size for path in streams if path.exists())
            r["absent_streams"] += sum(
                not path.exists()
                for path in streams[1 if "archive_bytes" in c else 0 :]
            )
            r["archive_bytes"] += c.get("archive_bytes", 0)
            cut = any(c.get(s + "_truncated") for s in ["stdout", "stderr", "tasks"])
            r["truncated"] += int(cut)
            r["output"] += size
            cmd.append(
                [
                    i,
                    o["stage"],
                    o.get("step"),
                    Path(args[0]).name if args else "",
                    c.get("elapsed_ms"),
                    c.get("exit_code"),
                    size,
                    cut,
                ]
            )
            if not streams[0].exists() or o["stage"] not in ["build", "test"]:
                continue
            for line in f.with_suffix(".stdout").read_bytes().splitlines():
                if not line.startswith(b"{"):
                    continue
                try:
                    v = json.loads(line)
                except (ValueError, RecursionError):
                    continue
                if not isinstance(v, dict):
                    continue
                if v.get("$message_type") == "diagnostic":
                    if v.get("level") == "error":
                        # Keep error families, not literal payloads or source context.
                        msg = str(v.get("message", "")).split("\n")[0][:160]
                        msg = re.sub(r"[`'\"][^`'\"]*[`'\"]|/[^ ]+|\d+", "…", msg)
                        symptoms[str(v.get("error_code")) + " · " + msg[:72]] += 1
                    codes[str(v.get("level")) + ":" + str(v.get("error_code"))] += 1
                if v.get("$message_type") == "artifact":
                    path = str(v.get("path", ""))
                    if path.startswith("/work/") and len(paths) < 64:
                        paths.append([i, path[:240]])
                    artifacts[Path(str(v.get("path"))).suffix[:20]] += 1
    r.update(
        commands=len(cmd),
        warnings=sum(v for k, v in codes.items() if k.startswith("warning:")),
        errors=sum(v for k, v in codes.items() if k.startswith("error:")),
        artifacts=sum(artifacts.values()),
        events=ev["start"],
        task_packages=len({k[0] for k in tasks}),
    )
    return dict(
        commands=cmd,
        events=ev,
        codes=codes,
        artifacts=artifacts,
        artifact_examples=paths,
        symptoms=symptoms,
        timeline=intervals,
        tasks=[[*k, v] for k, v in tasks.items()],
    )


def run(a):
    root = a.snapshot
    data = a.out / "data"
    rows = []
    attempts = []
    prog = load(root / "progress.json")
    done = prog["done"]
    for batch in prog["history"]:
        f = root / batch / "report/results.json"
        if not f.exists():
            f = root / batch / "recovered/results.json"
        for j, p in enumerate(load(f)["packages"]):
            attempts.append(
                dict(
                    module=p["path"],
                    batch=batch,
                    index=j,
                    outcome=p["outcome"],
                    final=done[p["path"]][:2] == [str(f.parent.relative_to(root)), j],
                )
            )
    result = load(root / "report/results.json")
    metrics = {m["module"]: m for m in load(root / "metrics.json")}
    counts = Counter(x["module"] for x in attempts)
    with (data / "details.jsonl").open("w") as out:
        for idx, p in enumerate(result.pop("packages")):
            key = p["path"]
            source, index, outcome = done[key]
            d = raw(root, source, index)
            assert outcome == p["outcome"] and load(d / "input.json")["request"] == key
            lock = load(d / "lock.json")
            r = stages(p)
            r.update(
                id=idx,
                source=source,
                local_id=index,
                attempts=counts[key],
                checksum=lock["selected"]["checksum"],
                deps=len(lock["dependencies"]) if "dependencies" in lock else None,
                tools=len(lock["tools"]) if "tools" in lock else None,
            )
            extra = commands(d, p, r)
            assert all(
                r[k] == v
                for k, v in metrics[key].items()
                if k in r and k != "tests" and not (k.endswith("_logs") and not v)
            ), key
            rows.append(r)
            steps = [
                [s["name"], x["name"], x["status"], x["record"].get("elapsed_ms")]
                for s in p["stages"]
                for x in s["steps"]
            ]
            print(json.dumps(dict(id=idx, steps=steps, **extra)), file=out)
    assert len(rows) == len(done) == sum(x["final"] for x in attempts)
    save(data / "evidence.json", rows)
    save(data / "attempts.json", attempts)
    save(data / "environment.json", result)
    print(len(rows), len(attempts), sum(r["tests"] or 0 for r in rows))
