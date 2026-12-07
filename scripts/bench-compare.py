#!/usr/bin/env python3
"""Compare two dengui benchmark summary files.

Ratios are candidate/baseline by p50: below 1.0 is faster, above 1.0 is a
regression. Exit code is nonzero when any case regresses beyond --threshold,
so this can guard CI or pre-commit performance checks once a baseline for the
reference machine exists.
"""

import argparse
import json
import sys
from pathlib import Path


def load(path):
    return json.loads(Path(path).read_text())


def p50(summary, case, rows):
    item = summary.get("cases", {}).get(case, {}).get(str(rows))
    if item is None:
        return None
    return item.get("p50_ms")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("baseline", type=Path)
    parser.add_argument("candidate", type=Path)
    parser.add_argument(
        "--threshold",
        type=float,
        default=1.1,
        help="p50 ratio above which a case counts as a regression",
    )
    parser.add_argument("--json", action="store_true")
    args = parser.parse_args()

    baseline = load(args.baseline)
    candidate = load(args.candidate)
    cases = sorted(set(baseline.get("cases", {})) | set(candidate.get("cases", {})))
    rows_list = sorted(
        {int(r) for r in baseline.get("rows", [])}
        | {int(r) for r in candidate.get("rows", [])}
    )

    report = {"type": "dengui_bench_compare", "threshold": args.threshold, "comparisons": []}
    regressions = []
    lines = []
    lines.append("| case | rows | baseline p50 ms | candidate p50 ms | ratio | verdict |")
    lines.append("|---|---:|---:|---:|---:|---|")
    for case in cases:
        if case == "clock_overhead":
            continue
        for rows in rows_list:
            b = p50(baseline, case, rows)
            c = p50(candidate, case, rows)
            if b is None or c is None or b == 0:
                continue
            ratio = c / b
            if ratio > args.threshold:
                verdict = "REGRESSION"
                regressions.append((case, rows, ratio))
            elif ratio < 1.0 / args.threshold:
                verdict = "improvement"
            else:
                verdict = "same"
            report["comparisons"].append(
                {
                    "case": case,
                    "rows": rows,
                    "baseline_p50_ms": b,
                    "candidate_p50_ms": c,
                    "ratio": ratio,
                    "verdict": verdict,
                }
            )
            lines.append(f"| `{case}` | {rows} | {b:.3f} | {c:.3f} | {ratio:.2f}x | {verdict} |")

    if args.json:
        print(json.dumps(report, separators=(",", ":")))
    else:
        print("\n".join(lines))
        if regressions:
            print()
            print("regressions beyond threshold:")
            for case, rows, ratio in regressions:
                print(f"- `{case}` at {rows} rows: {ratio:.2f}x slower")
        else:
            print()
            print("no regressions beyond threshold")

    return 1 if regressions else 0


if __name__ == "__main__":
    sys.exit(main())
