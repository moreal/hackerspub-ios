#!/usr/bin/env python3
"""Render a compact baseline-relative table from benchmark metrics JSON."""

from __future__ import annotations

import argparse
import json
from pathlib import Path


def delta(value: float, baseline: float) -> str:
    if baseline == 0:
        return "n/a" if value else "0.0%"
    return f"{((value - baseline) * 100.0 / baseline):+.1f}%"


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("metrics", type=Path, nargs="+")
    args = parser.parse_args()
    reports = [json.loads(path.read_text(encoding="utf-8")) for path in args.metrics]
    baseline = reports[0]

    print("| Run | Main active (non-AX) | Δ | AX share | AttributeGraph /1k | Δ | Layout /1k | Δ | PostView /1k | Δ | Apollo eq /1k | Δ | Date /1k | Δ | HTML /1k | Δ | Anchor /1k | Δ |")
    print("|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|")

    base_active = baseline["main_thread"]["active_excluding_accessibility_share_percent"]
    keys = [
        "attribute_graph",
        "layout_size_that_fits",
        "post_view_body",
        "apollo_equality",
        "date_formatting",
        "html_sizing",
        "anchor_reconciliation",
    ]
    for report in reports:
        active = report["main_thread"]["active_excluding_accessibility_share_percent"]
        cells = [
            report["label"],
            f"{active:.3f}%",
            delta(active, base_active),
            f"{report['xcuitest_accessibility']['share_of_main_percent']:.3f}%",
        ]
        for key in keys:
            value = report["selected_stacks"][key][
                "non_accessibility_per_1000_main_samples"
            ]
            base_value = baseline["selected_stacks"][key][
                "non_accessibility_per_1000_main_samples"
            ]
            cells.extend([f"{value:.3f}", delta(value, base_value)])
        print("| " + " | ".join(cells) + " |")


if __name__ == "__main__":
    main()
