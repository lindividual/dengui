#!/usr/bin/env python3
"""Run dengui core benchmarks across several sizes and emit a compact report.

The raw MoonBit benchmark output is JSONL. This wrapper preserves that
machine-readable data under dist/bench/ and prints a Markdown summary suitable
for agents, commit messages, and regression investigations.
"""

import argparse
import json
import platform
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def run_moon_version():
    try:
        return subprocess.check_output(
            ["moon", "version"], cwd=ROOT, text=True, stderr=subprocess.DEVNULL
        ).strip()
    except Exception:
        return "unknown"


def load_jsonl(path):
    rows = []
    for line in path.read_text().splitlines():
        if line.strip():
            rows.append(json.loads(line))
    return rows


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "--rows",
        type=int,
        nargs="+",
        default=[100, 500, 1000, 2000],
        help="workload sizes to run",
    )
    parser.add_argument("--iterations", type=int, default=15)
    parser.add_argument("--inner", type=int, default=3)
    parser.add_argument("--out", type=Path, default=ROOT / "dist" / "bench")
    parser.add_argument("--json", action="store_true", help="print summary JSON instead of Markdown")
    args = parser.parse_args()

    args.out.mkdir(parents=True, exist_ok=True)
    stamp = time.strftime("%Y%m%d-%H%M%S")
    all_results = {}
    case_order = []
    run_files = []

    for rows in args.rows:
        out_file = args.out / f"core-{stamp}-r{rows}.jsonl"
        cmd = [
            str(ROOT / "scripts" / "bench-core.sh"),
            "--rows",
            str(rows),
            "--iterations",
            str(args.iterations),
            "--inner",
            str(args.inner),
        ]
        with out_file.open("w") as fh:
            subprocess.run(cmd, cwd=ROOT, check=True, stdout=fh)
        run_files.append(str(out_file.relative_to(ROOT)))
        results = {}
        for item in load_jsonl(out_file):
            if item.get("type") != "result":
                continue
            case = item["case"]
            results[case] = item
            if case not in case_order:
                case_order.append(case)
        all_results[rows] = results

    summary = {
        "type": "dengui_core_benchmark_summary",
        "version": 1,
        "created_at": stamp,
        "system": platform.platform(),
        "machine": platform.machine(),
        "moon_version": run_moon_version(),
        "rows": args.rows,
        "iterations": args.iterations,
        "inner_iterations": args.inner,
        "raw_files": run_files,
        "cases": {
            case: {
                str(rows): all_results[rows].get(case)
                for rows in args.rows
                if all_results[rows].get(case) is not None
            }
            for case in case_order
        },
    }

    summary_path = args.out / f"core-{stamp}-summary.json"
    summary_path.write_text(json.dumps(summary, indent=2) + "\n")

    if args.json:
        print(json.dumps(summary, separators=(",", ":")))
        return 0

    print(f"raw files: {', '.join(run_files)}")
    print(f"summary: {summary_path.relative_to(ROOT)}")
    print()
    header_rows = "".join(f" {rows} rows p50 ms |" for rows in args.rows)
    print(f"| case | nodes@max |{header_rows}")
    print("|---|---:|" + "---:|" * len(args.rows))
    for case in case_order:
        if case == "clock_overhead":
            continue
        max_rows = max(args.rows)
        max_case = all_results.get(max_rows, {}).get(case, {})
        nodes = max_case.get("nodes", "")
        values = []
        for rows in args.rows:
            item = all_results.get(rows, {}).get(case)
            values.append("" if item is None else f"{item['p50_ms']:.3f}")
        print(f"| `{case}` | {nodes} | " + " | ".join(values) + " |")

    if len(args.rows) >= 2:
        a, b = args.rows[-2], args.rows[-1]
        print()
        print(f"scaling ratios ({b}/{a}, by p50):")
        for case in case_order:
            first = all_results.get(a, {}).get(case)
            second = all_results.get(b, {}).get(case)
            if not first or not second or not first.get("p50_ms"):
                continue
            print(f"- `{case}`: {second['p50_ms'] / first['p50_ms']:.2f}x")

    print()
    print(f"metadata at {max(args.rows)} rows:")
    for case in case_order:
        if case == "clock_overhead":
            continue
        item = all_results.get(max(args.rows), {}).get(case, {})
        keys = ("payload_bytes", "ops", "op_create", "op_update", "op_move", "commands")
        metadata = {key: item.get(key, 0) for key in keys}
        print(f"- `{case}`: {metadata}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
