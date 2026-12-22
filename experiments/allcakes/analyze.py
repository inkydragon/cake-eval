"""Run from the experiment directory. Each step consumes durable intermediates."""

import argparse
import importlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
STEPS = ["evidence", "registry", "dependencies", "archives", "statistics", "export"]
if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("step", choices=STEPS + ["all"], default="all", nargs="?")
    p.add_argument(
        "--snapshot", type=Path, default=ROOT / "run/allcakes-20261222-002555-iwzI"
    )
    p.add_argument("--out", type=Path, default=ROOT / "run/allcakes-analysis")
    p.add_argument("--cache", type=Path, default=ROOT / "_build/modules")
    p.add_argument(
        "--fetch", action="store_true", help="Fetch missing locked ZIPs only"
    )
    a = p.parse_args()
    a.root = ROOT
    if any(a.out.resolve().is_relative_to(x.resolve()) for x in (a.snapshot, a.cache)):
        p.error("Keep output separate from inputs")
    for d in ["data", "diagnostics", "archives"]:
        (a.out / d).mkdir(parents=True, exist_ok=True)
    for step in STEPS if a.step == "all" else [a.step]:
        print(step, flush=True)
        importlib.import_module("analysis." + step).run(a)
