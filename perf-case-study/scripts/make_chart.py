"""Before/after run-time chart from results/summary.csv (written by bench.ps1).

Writes results/benchmark_chart.png (2560x1538) and
results/benchmark_chart_1280x769.png (Fiverr gallery size).
Every number on the chart comes from summary.csv and hardware.txt.
"""
import csv
import re
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402

RESULTS = Path(__file__).resolve().parent.parent / "results"

SURFACE = "#fcfcfb"
TEXT_PRIMARY = "#0b0b0b"
TEXT_SECONDARY = "#52514e"
GRID = "#e4e3df"
BASELINE_FILL = "#a3a29c"  # the original code: neutral
STEP_FILL = "#2a78d6"  # each optimisation step: one hue

LABELS = {
    "v0": "v0  original\nstd::regex + getline + std::map",
    "v1": "v1  hand-written parser",
    "v2": "v2  one file read, hash map,\nnth_element",
    "v3": "v3  v2 split across\n{threads} threads",
}


def load():
    with open(RESULTS / "summary.csv", newline="", encoding="utf-8-sig") as f:
        rows = list(csv.DictReader(f))
    hw = dict(
        line.split(": ", 1)
        for line in (RESULTS / "hardware.txt").read_text(encoding="utf-8-sig").splitlines()
        if ": " in line
    )
    sessions_file = RESULTS / "sessions.csv"
    sessions = []
    if sessions_file.exists():
        with open(sessions_file, newline="", encoding="utf-8-sig") as f:
            sessions = [float(r["speedup"]) for r in csv.DictReader(f)]
    return rows, hw, sessions


def fmt_time(ms: float) -> str:
    return f"{ms / 1000:.2f} s" if ms >= 1000 else f"{ms:.0f} ms"


def draw(rows, hw, sessions, path: Path, dpi: int):
    fig, ax = plt.subplots(figsize=(12.8, 7.69), dpi=dpi)
    fig.patch.set_facecolor(SURFACE)
    ax.set_facecolor(SURFACE)

    rows = list(reversed(rows))  # v0 at the top
    medians = [float(r["median_ms"]) for r in rows]
    y = range(len(rows))
    colors = [BASELINE_FILL if r["variant"] == "v0" else STEP_FILL for r in rows]
    ax.barh(list(y), medians, height=0.34, color=colors, zorder=2)

    top = max(medians)
    for yi, r, m in zip(y, rows, medians):
        speed = float(r["speedup"])
        label = fmt_time(m) if r["variant"] == "v0" else f"{fmt_time(m)}   {speed:g}x faster"
        ax.text(m + top * 0.012, yi, label, va="center", ha="left", fontsize=15,
                color=TEXT_PRIMARY, fontweight="bold")

    ax.set_yticks(list(y))
    ax.set_yticklabels([LABELS.get(r["variant"], r["variant"]).format(threads=r["threads"]) for r in rows],
                       fontsize=12.5,
                       color=TEXT_PRIMARY)
    ax.tick_params(axis="y", length=0, pad=10)
    ax.tick_params(axis="x", colors=TEXT_SECONDARY, labelsize=11, length=0)
    ax.set_xlim(0, top * 1.2)
    ax.xaxis.set_major_formatter(matplotlib.ticker.FuncFormatter(lambda v, _: f"{v / 1000:g} s"))
    ax.grid(axis="x", color=GRID, linewidth=1, zorder=0)
    for side in ("top", "right", "left"):
        ax.spines[side].set_visible(False)
    ax.spines["bottom"].set_color(GRID)

    first, last = rows[-1], rows[0]
    m = re.search(r"([\d,]+) lines, ([\d.]+) MB", hw.get("input", ""))
    lines, mb = (f"{int(m.group(1).replace(',', '')):,}", round(float(m.group(2)))) if m else ("?", "?")
    cpu = re.sub(r"\((R|TM)\)|CPU ", "", hw.get("cpu", "?")).replace("  ", " ").strip()
    v = re.search(r"Version (\d+\.\d+)", hw.get("compiler", ""))
    compiler = f"MSVC {v.group(1)}, Release /O2, x64" if v else hw.get("compiler", "")
    os_name = re.sub(r"Microsoft |\s+\d+\.\d+\.\d+$", "", hw.get("os", "?"))

    # Headline: the range over every measured session (sessions.csv), not
    # just the session drawn below, so the figure is not the best case.
    if len(sessions) > 1:
        lo, hi = min(sessions), max(sessions)
        headline = f"over {int(lo // 10 * 10)}x faster" if lo >= 10 else f"{lo:.0f}-{hi:.0f}x faster"
        spread = f"Across {len(sessions)} measured sessions: {lo:.0f}x to {hi:.0f}x. "
    else:
        headline, spread = f"{float(last['speedup']):.0f}x faster", ""
    fig.text(0.035, 0.93, f"C++ log analysis: same output, {headline}",
             fontsize=24, fontweight="bold", color=TEXT_PRIMARY, ha="left")
    fig.text(0.035, 0.885,
             f"{spread}Bars: one session, median of {first['runs']} runs per version, {lines}-line ({mb} MB) "
             "log, file read included.",
             fontsize=12.5, color=TEXT_SECONDARY, ha="left")
    fig.text(0.035, 0.03, f"Measured on {cpu}, {hw.get('ram', '?')} RAM, {os_name}, {compiler}.",
             fontsize=10.5, color=TEXT_SECONDARY, ha="left")

    fig.subplots_adjust(left=0.27, right=0.97, top=0.82, bottom=0.12)
    fig.savefig(path, dpi=dpi, facecolor=SURFACE)
    plt.close(fig)


def main():
    rows, hw, sessions = load()
    draw(rows, hw, sessions, RESULTS / "benchmark_chart.png", 200)
    draw(rows, hw, sessions, RESULTS / "benchmark_chart_1280x769.png", 100)
    print("wrote", RESULTS / "benchmark_chart.png")
    print("wrote", RESULTS / "benchmark_chart_1280x769.png")


if __name__ == "__main__":
    main()
