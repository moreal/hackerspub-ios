#!/usr/bin/env python3
"""Extract comparable Explore-scroll metrics from an Apple `sample` report."""

from __future__ import annotations

import argparse
import json
import re
from dataclasses import dataclass, field
from pathlib import Path
from typing import Pattern


CATEGORIES: dict[str, Pattern[str]] = {
    "attribute_graph": re.compile(
        r"AttributeGraph|\bAG::|AGDispatch|AGGraph|UpdateStack::update"
    ),
    "layout_size_that_fits": re.compile(r"sizeThatFits"),
    "post_view_body": re.compile(r"PostView\.body|PostView.*body\.getter"),
    "apollo_equality": re.compile(
        r"fieldsForEquality|SelectionSet.*(?:==|equality)|DataDict.*(?:==|equality)"
    ),
    "date_formatting": re.compile(r"DateFormatHelper|ISO8601DateFormatter"),
    "html_sizing": re.compile(
        r"InteractiveHTMLTextView|HTMLText.*sizeThatFits|NSAttributedString.*boundingRect|"
        r"NSTextStorage|NSLayoutManager"
    ),
    "anchor_reconciliation": re.compile(
        r"FeedAnchorScrollView|FeedScrollMetricsProbe|receiveRowFrame|"
        r"updateViewportSnapshot|FeedScroll.*Reconciliation"
    ),
}

ACCESSIBILITY = re.compile(
    r"Accessibility|AXRuntime|UIAccessibility|_accessibility|accessibility",
    re.IGNORECASE,
)
WAITING = re.compile(
    r"mach_msg(?:2)?_trap|semaphore_wait_trap|__ulock_wait|__psynch_cvwait|"
    r"kevent(?:64)?\b|\bpoll\b|\bselect\b|nanosleep|__workq_kernreturn"
)


@dataclass
class Node:
    count: int
    symbol: str
    depth: int
    children: list["Node"] = field(default_factory=list)


def arguments() -> argparse.Namespace:
    parser = argparse.ArgumentParser()
    parser.add_argument("sample", type=Path)
    parser.add_argument("--label", required=True)
    parser.add_argument("--requested-duration", type=float, default=45.0)
    parser.add_argument("--requested-interval-ms", type=float, default=3.0)
    parser.add_argument("--run-metadata", type=Path)
    parser.add_argument("--json-output", type=Path, required=True)
    parser.add_argument("--markdown-output", type=Path, required=True)
    return parser.parse_args()


def parse_main_thread(text: str) -> tuple[Node, int]:
    lines = text.splitlines()
    header_index = None
    root = None
    header_pattern = re.compile(
        r"^\s*(\d+)\s+Thread_\S+.*(?:com\.apple\.main-thread|Main Thread)"
    )
    for index, line in enumerate(lines):
        match = header_pattern.match(line)
        if match:
            header_index = index
            root = Node(int(match.group(1)), "com.apple.main-thread", 0)
            break
    if header_index is None or root is None:
        raise ValueError("sample report has no com.apple.main-thread call graph")

    stack: dict[int, Node] = {0: root}
    node_pattern = re.compile(r"^([^\d]*?)(\d+)\s+(.+)$")
    thread_pattern = re.compile(r"^\s*\d+\s+Thread_")
    parsed_nodes = 0
    for line in lines[header_index + 1 :]:
        if thread_pattern.match(line):
            break
        match = node_pattern.match(line)
        if not match:
            continue
        count_column = match.start(2)
        depth = max(1, (count_column - 4) // 2)
        parent_depth = depth - 1
        while parent_depth not in stack and parent_depth > 0:
            parent_depth -= 1
        parent = stack[parent_depth]
        node = Node(int(match.group(2)), match.group(3).strip(), depth)
        parent.children.append(node)
        stack[depth] = node
        for stale_depth in [key for key in stack if key > depth]:
            del stack[stale_depth]
        parsed_nodes += 1

    if parsed_nodes == 0:
        raise ValueError("main-thread call graph is empty")
    return root, parsed_nodes


def observations(root: Node) -> list[tuple[int, str]]:
    result: list[tuple[int, str]] = []

    def visit(node: Node, path: list[str]) -> None:
        current_path = path + [node.symbol]
        child_total = sum(child.count for child in node.children)
        self_count = max(0, node.count - child_total)
        if self_count:
            result.append((self_count, "\n".join(current_path)))
        for child in node.children:
            visit(child, current_path)

    visit(root, [])
    return result


def parse_key_values(path: Path | None) -> dict[str, str]:
    if path is None or not path.exists():
        return {}
    values: dict[str, str] = {}
    for line in path.read_text(encoding="utf-8").splitlines():
        if "=" in line:
            key, value = line.split("=", 1)
            values[key] = value
    return values


def percentage(value: int, denominator: int) -> float:
    return round((100.0 * value / denominator), 3) if denominator else 0.0


def main() -> None:
    args = arguments()
    text = args.sample.read_text(encoding="utf-8", errors="replace")
    root, parsed_nodes = parse_main_thread(text)
    samples = observations(root)
    reconstructed = sum(count for count, _ in samples)
    if reconstructed != root.count:
        raise ValueError(
            f"call graph reconstruction mismatch: {reconstructed} != {root.count}"
        )

    waiting = sum(count for count, path in samples if WAITING.search(path))
    accessibility = sum(count for count, path in samples if ACCESSIBILITY.search(path))
    accessibility_active = sum(
        count
        for count, path in samples
        if ACCESSIBILITY.search(path) and not WAITING.search(path)
    )
    active = root.count - waiting
    active_excluding_accessibility = sum(
        count
        for count, path in samples
        if not WAITING.search(path) and not ACCESSIBILITY.search(path)
    )

    category_metrics: dict[str, dict[str, int | float]] = {}
    for name, pattern in CATEGORIES.items():
        selected = [(count, path) for count, path in samples if pattern.search(path)]
        total = sum(count for count, _ in selected)
        ax_overlap = sum(
            count for count, path in selected if ACCESSIBILITY.search(path)
        )
        non_ax = total - ax_overlap
        category_metrics[name] = {
            "main_samples": total,
            "per_1000_main_samples": round(1000.0 * total / root.count, 3),
            "non_accessibility_samples": non_ax,
            "non_accessibility_per_1000_main_samples": round(
                1000.0 * non_ax / root.count, 3
            ),
            "accessibility_overlap_samples": ax_overlap,
        }

    metadata = parse_key_values(args.run_metadata)
    expected_samples = round(
        args.requested_duration * 1000.0 / args.requested_interval_ms
    )
    payload = {
        "schema_version": 1,
        "label": args.label,
        "sample": {
            "requested_duration_seconds": args.requested_duration,
            "requested_interval_ms": args.requested_interval_ms,
            "expected_samples_per_thread": expected_samples,
            "main_thread_samples": root.count,
            "sample_coverage_percent": round(100.0 * root.count / expected_samples, 3),
            "parsed_main_thread_nodes": parsed_nodes,
        },
        "main_thread": {
            "waiting_samples": waiting,
            "active_samples": active,
            "active_share_percent": percentage(active, root.count),
            "active_excluding_accessibility_samples": active_excluding_accessibility,
            "active_excluding_accessibility_share_percent": percentage(
                active_excluding_accessibility, root.count
            ),
        },
        "xcuitest_accessibility": {
            "samples": accessibility,
            "share_of_main_percent": percentage(accessibility, root.count),
            "active_samples": accessibility_active,
            "active_share_of_main_percent": percentage(
                accessibility_active, root.count
            ),
        },
        "selected_stacks": category_metrics,
        "run_metadata": metadata,
    }
    args.json_output.write_text(
        json.dumps(payload, indent=2, sort_keys=True) + "\n", encoding="utf-8"
    )

    rows = []
    for name, metric in category_metrics.items():
        rows.append(
            f"| `{name}` | {metric['main_samples']} | "
            f"{metric['non_accessibility_samples']} | "
            f"{metric['accessibility_overlap_samples']} | "
            f"{metric['non_accessibility_per_1000_main_samples']} |"
        )
    markdown = f"""# Explore scroll benchmark: {args.label}

The primary comparison numbers are the active share excluding accessibility and
the non-accessibility selected-stack counts. Counts are also normalized per
1,000 main-thread samples so reports remain comparable if `sample` loses a few
ticks during attachment or symbolication.

| Metric | Value |
|---|---:|
| Requested sampling | {args.requested_duration:g}s at {args.requested_interval_ms:g}ms |
| Main-thread samples | {root.count} / {expected_samples} expected ({payload['sample']['sample_coverage_percent']}%) |
| Main-thread active | {active} ({payload['main_thread']['active_share_percent']}%) |
| Active excluding XCTest accessibility | {active_excluding_accessibility} ({payload['main_thread']['active_excluding_accessibility_share_percent']}%) |
| XCTest accessibility stacks | {accessibility} ({payload['xcuitest_accessibility']['share_of_main_percent']}%) |
| XCTest accessibility active stacks | {accessibility_active} ({payload['xcuitest_accessibility']['active_share_of_main_percent']}%) |

| Selected stack | All main samples | Non-AX samples | AX overlap | Non-AX / 1,000 main |
|---|---:|---:|---:|---:|
{chr(10).join(rows)}

## Interpretation limits

- Simulator CPU sampling is appropriate for relative branch comparisons, not
  device hitch counts or absolute frame-time claims. Animation Hitches is not
  supported on Simulator.
- XCTest still injects gestures. Accessibility work is reported separately,
  and any selected stack reached from accessibility is removed from the
  `Non-AX` column rather than silently attributed to product scrolling.
- The 10-second warmup and fixed 12-gesture/45-second schedule reduce variance,
  but network pagination, image-cache state, simulator host load, and feed
  content can still change results. Run each branch at least three times for a
  confidence interval before claiming small improvements.
- `sample` is statistical: low counts can move by several samples between runs.
"""
    args.markdown_output.write_text(markdown, encoding="utf-8")
    print(markdown)


if __name__ == "__main__":
    main()
