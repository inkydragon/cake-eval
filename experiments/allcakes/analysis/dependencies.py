"""Per-target graph extraction. Never connect paths from different resolutions."""

import json
from collections import Counter, defaultdict

from .evidence import load, raw, save


def depth(nodes, edges, root):
    adj = defaultdict(set)
    memo = {}
    active = set()
    for e in edges:
        adj[e["from"]].add(e["to"])

    def visit(n):
        if n in active:
            raise ValueError("cycle")
        if n not in memo:
            active.add(n)
            memo[n] = max((1 + visit(m) for m in adj[n]), default=0)
            active.remove(n)
        return memo[n]

    try:
        return visit(root)
    except (ValueError, RecursionError):
        return None


def graph(d, detail, r):
    graphs = {}
    bad = 0
    for i, stage, step, exe, ms, exit, size, cut in detail["commands"]:
        if (
            exe not in ("moon", "sh")
            or step not in ("workspace", "dependencies")
            or exit
        ):
            continue
        f = d / "commands" / str(i)
        args = load(f.with_suffix(".json"))["argv"]
        if args[1:2] != ["tree"] and args[3:4] != ["probe"]:
            continue
        try:
            g = load(f.with_suffix(".stdout"))
        except (ValueError, OSError):
            bad += 1
            continue
        if g.get("status") == "success":
            graphs["package" if "--package" in args else step] = g
    mod = graphs.get("workspace") or graphs.get("dependencies")
    info = dict(bad_graphs=bad)
    if mod:
        nodes = mod["modules"]
        root = next(
            (
                i
                for i, x in enumerate(nodes)
                if x["name"] == r["name"] and x["version"] == r["version"]
            ),
            None,
        )
        if root is not None:
            direct = {e["to"] for e in mod["edges"] if e["from"] == root}
            info.update(
                direct=sorted(nodes[i]["name"] for i in direct),
                depth=depth(nodes, mod["edges"], root),
                graph="workspace" if "workspace" in graphs else "probe",
                edges=[
                    [nodes[e["from"]]["name"], nodes[e["to"]]["name"], e.get("kind")]
                    for e in mod["edges"]
                    if nodes[e["from"]]["name"] != "cake-eval/probe"
                ],
            )
    if "package" in graphs:
        g = graphs["package"]
        n = g["nodes"]
        own = set(g["root"])

        def pkg(i):
            return (n[i]["module"] + "/" + n[i]["rel"]).rstrip("/")

        info.update(
            packages=len(own),
            imports=[
                [pkg(e["from"]), pkg(e["to"]), e["kinds"]]
                for e in g["edges"]
                if e["from"] in own
            ],
        )
    return info


def run(a):
    data = a.out / "data"
    rows = load(data / "registry.json")
    down = Counter()
    immediate = Counter()
    with (
        (data / "graphs.jsonl").open("w") as out,
        (data / "details.jsonl").open() as details,
    ):
        for r, line in zip(rows, details, strict=True):
            d = raw(a.snapshot, r["source"], r["local_id"])
            detail = json.loads(line)
            assert r["id"] == detail["id"]
            g = graph(d, detail, r)
            lock = load(d / "lock.json")
            deps = {x["name"]: x["version"] for x in lock.get("dependencies", [])}
            down.update(deps.keys())
            immediate.update(g.get("direct", []))
            r.update(
                direct=len(g["direct"]) if "direct" in g else None,
                depth=g.get("depth"),
                graph=g.get("graph"),
                package_roots=g.get("packages"),
                bad_graphs=g["bad_graphs"],
            )
            print(json.dumps(dict(id=r["id"], dependencies=deps, **g)), file=out)
    for r in rows:
        r.update(downstream=down[r["name"]], direct_users=immediate[r["name"]])
    print(Counter(x["graph"] for x in rows), down.most_common(5))
    save(data / "targets.json", rows)
