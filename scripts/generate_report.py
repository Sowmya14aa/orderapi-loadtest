"""
Parses real Apache JMeter JTL CSV result files and generates:
  1. results/summary.json             (exact numbers from the executed run)
  2. results/comparison_table.md      (Before vs. After Markdown table)
  3. results/before_vs_after_chart.svg (crisp vector chart for GitHub README)

Uses only the Python standard library so anyone can run it without pip installs.
"""

import csv
import json
import math
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
RESULTS_DIR = ROOT / "results"
USER_COUNTS = [5, 50, 100]


def percentile(sorted_values: list[float], pct: float) -> float:
    """Nearest-rank percentile matching common performance reporting."""
    if not sorted_values:
        return 0.0
    rank = math.ceil((pct / 100.0) * len(sorted_values))
    idx = max(0, min(len(sorted_values) - 1, rank - 1))
    return sorted_values[idx]


def parse_jtl(jtl_path: Path) -> dict:
    """Reads a JMeter CSV JTL file and computes real performance metrics."""
    elapsed_ms: list[float] = []
    errors = 0
    min_start = None
    max_end = None

    with jtl_path.open("r", encoding="utf-8", newline="") as f:
        reader = csv.DictReader(f)
        for row in reader:
            ts = int(row["timeStamp"])
            elapsed = float(row["elapsed"])
            ok = row["success"].strip().lower() == "true"

            elapsed_ms.append(elapsed)
            if not ok:
                errors += 1

            end_ts = ts + elapsed
            if min_start is None or ts < min_start:
                min_start = ts
            if max_end is None or end_ts > max_end:
                max_end = end_ts

    total = len(elapsed_ms)
    if total == 0:
        raise ValueError(f"No samples found in {jtl_path}")

    elapsed_ms.sort()
    duration_sec = max((max_end - min_start) / 1000.0, 0.001)
    avg_ms = sum(elapsed_ms) / total
    rps = total / duration_sec
    error_pct = (errors / total) * 100.0

    return {
        "samples": total,
        "duration_sec": round(duration_sec, 2),
        "avg_ms": round(avg_ms, 2),
        "p50_ms": round(percentile(elapsed_ms, 50), 2),
        "p95_ms": round(percentile(elapsed_ms, 95), 2),
        "p99_ms": round(percentile(elapsed_ms, 99), 2),
        "min_ms": round(elapsed_ms[0], 2),
        "max_ms": round(elapsed_ms[-1], 2),
        "rps": round(rps, 2),
        "errors": errors,
        "error_pct": round(error_pct, 2),
    }


def pct_latency_reduction(before: float, after: float) -> float:
    if before <= 0:
        return 0.0
    return ((before - after) / before) * 100.0


def format_latency_change(before: float, after: float) -> str:
    change = pct_latency_reduction(before, after)
    if change >= 0:
        return f"{change:.1f}% faster"
    return f"{abs(change):.1f}% slower"


def build_markdown_table(summary: dict) -> str:
    lines = [
        "| Users | Metric | BEFORE (No Index) | AFTER (Composite Index) | Change |",
        "| ---: | :--- | ---: | ---: | ---: |",
    ]
    for users in USER_COUNTS:
        key = str(users)
        b = summary["before"][key]
        a = summary["after"][key]

        avg_label = format_latency_change(b["avg_ms"], a["avg_ms"])
        p95_label = format_latency_change(b["p95_ms"], a["p95_ms"])
        rps_mult = (a["rps"] / b["rps"]) if b["rps"] > 0 else 0.0
        rps_pct = ((a["rps"] - b["rps"]) / b["rps"] * 100.0) if b["rps"] > 0 else 0.0

        lines.append(
            f"| {users} | Avg Latency | {b['avg_ms']:.2f} ms | {a['avg_ms']:.2f} ms | {avg_label} |"
        )
        lines.append(
            f"| {users} | p95 Latency | {b['p95_ms']:.2f} ms | {a['p95_ms']:.2f} ms | {p95_label} |"
        )
        lines.append(
            f"| {users} | Throughput | {b['rps']:.2f} RPS | {a['rps']:.2f} RPS | {rps_mult:.2f}x ({rps_pct:+.1f}%) |"
        )
        lines.append(
            f"| {users} | Error Rate | {b['error_pct']:.2f}% | {a['error_pct']:.2f}% | {b['errors']} -> {a['errors']} errors |"
        )
        lines.append(
            f"| {users} | Total Requests | {b['samples']} | {a['samples']} | {b['duration_sec']:.1f}s / {a['duration_sec']:.1f}s |"
        )
    return "\n".join(lines) + "\n"


def draw_grouped_bar_panel(
    x0: float,
    y0: float,
    width: float,
    height: float,
    title: str,
    unit: str,
    before_vals: list[float],
    after_vals: list[float],
    lower_is_better: bool,
) -> str:
    """Returns SVG markup for one clean grouped bar chart panel."""
    pad_left, pad_right, pad_top, pad_bottom = 58, 16, 44, 44
    plot_x = x0 + pad_left
    plot_y = y0 + pad_top
    plot_w = width - pad_left - pad_right
    plot_h = height - pad_top - pad_bottom

    raw_max = max(max(before_vals), max(after_vals), 1.0)
    y_max = raw_max * 1.22

    parts = [
        f'<rect x="{x0}" y="{y0}" width="{width}" height="{height}" rx="12" fill="#ffffff" stroke="#e2e8f0" stroke-width="1"/>',
        f'<text x="{x0 + width / 2:.1f}" y="{y0 + 26}" text-anchor="middle" font-size="14" font-weight="700" fill="#0f172a">{title}</text>',
    ]

    # Horizontal gridlines (4 ticks)
    for step in range(5):
        frac = step / 4.0
        val = y_max * frac
        gy = plot_y + plot_h - frac * plot_h
        parts.append(
            f'<line x1="{plot_x:.1f}" y1="{gy:.1f}" x2="{plot_x + plot_w:.1f}" y2="{gy:.1f}" stroke="#f1f5f9" stroke-width="1"/>'
        )
        label = f"{val:.0f}" if y_max >= 10 else f"{val:.1f}"
        parts.append(
            f'<text x="{plot_x - 8:.1f}" y="{gy + 4:.1f}" text-anchor="end" font-size="10.5" fill="#64748b">{label}</text>'
        )

    parts.append(
        f'<line x1="{plot_x:.1f}" y1="{plot_y + plot_h:.1f}" x2="{plot_x + plot_w:.1f}" y2="{plot_y + plot_h:.1f}" stroke="#94a3b8" stroke-width="1.2"/>'
    )

    group_w = plot_w / len(USER_COUNTS)
    bar_w = group_w * 0.30
    gap = 6

    for idx, users in enumerate(USER_COUNTS):
        cx = plot_x + idx * group_w + group_w / 2.0
        b_val = before_vals[idx]
        a_val = after_vals[idx]

        bh = (b_val / y_max) * plot_h
        ah = (a_val / y_max) * plot_h

        bx = cx - bar_w - gap / 2.0
        ax = cx + gap / 2.0
        by = plot_y + plot_h - bh
        ay = plot_y + plot_h - ah

        parts.append(f'<rect x="{bx:.1f}" y="{by:.1f}" width="{bar_w:.1f}" height="{max(bh, 2):.1f}" rx="4" fill="#ef4444"/>')
        parts.append(f'<rect x="{ax:.1f}" y="{ay:.1f}" width="{bar_w:.1f}" height="{max(ah, 2):.1f}" rx="4" fill="#10b981"/>')

        b_lbl = f"{b_val:.1f}" if b_val < 100 else f"{b_val:.0f}"
        a_lbl = f"{a_val:.1f}" if a_val < 100 else f"{a_val:.0f}"
        parts.append(f'<text x="{bx + bar_w / 2:.1f}" y="{by - 6:.1f}" text-anchor="middle" font-size="10" font-weight="600" fill="#b91c1c">{b_lbl}</text>')
        parts.append(f'<text x="{ax + bar_w / 2:.1f}" y="{ay - 6:.1f}" text-anchor="middle" font-size="10" font-weight="600" fill="#047857">{a_lbl}</text>')

        parts.append(f'<text x="{cx:.1f}" y="{plot_y + plot_h + 18:.1f}" text-anchor="middle" font-size="11.5" font-weight="600" fill="#334155">{users} Users</text>')

    note = f"{unit} ({'lower is better' if lower_is_better else 'higher is better'})"
    parts.append(
        f'<text x="{x0 + width / 2:.1f}" y="{y0 + height - 10:.1f}" text-anchor="middle" font-size="10" fill="#64748b">{note}</text>'
    )
    return "\n".join(parts)


def build_svg_chart(summary: dict) -> str:
    w, h = 1140, 420
    avg_b = [summary["before"][str(u)]["avg_ms"] for u in USER_COUNTS]
    avg_a = [summary["after"][str(u)]["avg_ms"] for u in USER_COUNTS]
    p95_b = [summary["before"][str(u)]["p95_ms"] for u in USER_COUNTS]
    p95_a = [summary["after"][str(u)]["p95_ms"] for u in USER_COUNTS]
    rps_b = [summary["before"][str(u)]["rps"] for u in USER_COUNTS]
    rps_a = [summary["after"][str(u)]["rps"] for u in USER_COUNTS]

    panel1 = draw_grouped_bar_panel(24, 96, 350, 296, "Average Response Time", "ms", avg_b, avg_a, True)
    panel2 = draw_grouped_bar_panel(395, 96, 350, 296, "p95 Latency", "ms", p95_b, p95_a, True)
    panel3 = draw_grouped_bar_panel(766, 96, 350, 296, "Throughput", "req/sec", rps_b, rps_a, False)

    return f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w} {h}" width="{w}" height="{h}" font-family="Segoe UI, Arial, Helvetica, sans-serif">
  <rect x="0" y="0" width="{w}" height="{h}" fill="#f8fafc"/>
  <text x="{w / 2:.0f}" y="36" text-anchor="middle" font-size="20" font-weight="700" fill="#0f172a">OrderAPI LoadTest: BEFORE vs. AFTER SQL Composite Index</text>
  <text x="{w / 2:.0f}" y="58" text-anchor="middle" font-size="12.5" fill="#475569">Spring Boot 3.4 + MySQL 8 (10,000 orders) | Apache JMeter 5.6.3 | Actual Measured Runs</text>
  <g transform="translate(415, 70)">
    <rect x="0" y="0" width="14" height="12" rx="3" fill="#ef4444"/>
    <text x="20" y="10" font-size="12" font-weight="600" fill="#334155">BEFORE (No Index)</text>
    <rect x="160" y="0" width="14" height="12" rx="3" fill="#10b981"/>
    <text x="180" y="10" font-size="12" font-weight="600" fill="#334155">AFTER (Composite Index)</text>
  </g>
  {panel1}
  {panel2}
  {panel3}
</svg>
"""


def main() -> None:
    summary = {"before": {}, "after": {}}
    for phase in ("before", "after"):
        for users in USER_COUNTS:
            jtl_path = RESULTS_DIR / phase / f"results_{users}.jtl"
            if not jtl_path.exists():
                raise FileNotFoundError(f"Missing JTL file: {jtl_path}")
            summary[phase][str(users)] = parse_jtl(jtl_path)

    (RESULTS_DIR / "summary.json").write_text(json.dumps(summary, indent=2) + "\n", encoding="utf-8")
    (RESULTS_DIR / "comparison_table.md").write_text(build_markdown_table(summary), encoding="utf-8")
    (RESULTS_DIR / "before_vs_after_chart.svg").write_text(build_svg_chart(summary), encoding="utf-8")

    print("Generated:")
    print(f"  - {RESULTS_DIR / 'summary.json'}")
    print(f"  - {RESULTS_DIR / 'comparison_table.md'}")
    print(f"  - {RESULTS_DIR / 'before_vs_after_chart.svg'}")


if __name__ == "__main__":
    main()
