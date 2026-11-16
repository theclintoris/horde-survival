"""Render the test-results log to a chart and a markdown table.

Usage:
    python tools/testing_report.py

Reads  docs/testing-results.csv
Writes docs/testing-progress.png and docs/testing-results.md

The CSV is the record. One row per completed task, appended when the suite is
green at that task's HEAD. `tests` is the cumulative passing count, `red_*` is
the RED run that preceded it (blank when it was not captured), and `defects`
counts the plan/test/story defects that task surfaced (D-numbers in
.superpowers/sdd/.../progress.md).
"""

import csv
import io
import math
import os

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CSV_PATH = os.path.join(ROOT, "docs", "testing-results.csv")
PNG_PATH = os.path.join(ROOT, "docs", "testing-progress.png")
MD_PATH = os.path.join(ROOT, "docs", "testing-results.md")

TARGET_TESTS = 90
TOTAL_TASKS = 20

INK = (24, 30, 44)
MUTED = (108, 118, 138)
GRID = (222, 227, 235)
BLUE = (42, 96, 214)
BLUE_SOFT = (214, 226, 250)
AMBER = (222, 138, 30)
GREEN = (34, 138, 92)


def load_rows():
    rows = []
    with io.open(CSV_PATH, encoding="utf-8", newline="") as handle:
        for raw in csv.DictReader(handle):
            def num(key, cast=float):
                value = (raw.get(key) or "").strip()
                return cast(value) if value else None

            rows.append(
                {
                    "task": num("task", int),
                    "date": (raw.get("date") or "").strip(),
                    "commit": (raw.get("commit") or "").strip(),
                    "tests": num("tests", int) or 0,
                    "red_passed": num("red_passed", int),
                    "red_failed": num("red_failed", int),
                    "defects": num("defects", int) or 0,
                    "note": (raw.get("note") or "").strip(),
                }
            )
    rows.sort(key=lambda row: row["task"])
    return rows


def font(size, bold=False):
    candidates = [
        os.path.join(os.environ.get("WINDIR", r"C:\Windows"), "Fonts", "arialbd.ttf" if bold else "arial.ttf"),
        os.path.join(os.environ.get("WINDIR", r"C:\Windows"), "Fonts", "segoeuib.ttf" if bold else "segoeui.ttf"),
    ]
    for path in candidates:
        if os.path.exists(path):
            return ImageFont.truetype(path, size)
    return ImageFont.load_default()


def text(draw, xy, value, size=18, bold=False, fill=INK, anchor="la"):
    draw.text(xy, value, font=font(size, bold), fill=fill, anchor=anchor)


def render(rows):
    width, height = 1400, 880
    image = Image.new("RGB", (width, height), (255, 255, 255))
    draw = ImageDraw.Draw(image)

    left, right = 96, width - 48
    top_1, top_2 = 132, 520
    bot_1, bot_2 = 600, 806

    text(draw, (left, 48), "Horde Survival - vertical slice testing progress", 30, True)
    text(draw, (left, 88), "Cumulative passing tests at each task's green HEAD (target 90)", 18, fill=MUTED)

    label_w = 34

    def x_for(task):
        return left + label_w + (task - 1) * (right - left - label_w) / (TOTAL_TASKS - 1)

    def top_y(value):
        return top_2 - (value / TARGET_TESTS) * (top_2 - top_1)

    # horizontal grid
    step = 10
    value = 0
    while value <= TARGET_TESTS:
        y = top_y(value)
        draw.line([(left, y), (right, y)], fill=GRID)
        text(draw, (left - 12, y), str(value), 14, fill=MUTED, anchor="rm")
        value += step

    # target line
    y_target = top_y(TARGET_TESTS)
    for x in range(left, right, 14):
        draw.line([(x, y_target), (x + 7, y_target)], fill=GREEN, width=2)
    label = "target %d" % TARGET_TESTS
    box = draw.textbbox((0, 0), label, font=font(14, True))
    label_x = right - (box[2] - box[0]) - 6
    label_y = y_target - 20
    draw.rectangle(
        [(label_x - 4, label_y - 2), (label_x + (box[2] - box[0]) + 4, label_y + (box[3] - box[1]) + 4)],
        fill=(255, 255, 255),
    )
    text(draw, (label_x, label_y), label, 14, True, GREEN)

    points = [(x_for(row["task"]), top_y(row["tests"]), row) for row in rows]

    # shaded area + step line
    if points:
        polygon = [(points[0][0], top_2)]
        for index, (x, y, _row) in enumerate(points):
            if index:
                previous_x = points[index - 1][0]
                polygon.append((x, points[index - 1][1]))
            polygon.append((x, y))
        polygon.append((points[-1][0], top_2))
        draw.polygon(polygon, fill=BLUE_SOFT)

        for index in range(1, len(points)):
            draw.line([points[index - 1][:2], points[index][:2]], fill=BLUE, width=3)

        for x, y, row in points:
            draw.ellipse([(x - 5, y - 5), (x + 5, y + 5)], fill=BLUE, outline=(255, 255, 255))
            text(draw, (x, y - 16), str(row["tests"]), 15, True, BLUE, anchor="mb")

    # x labels
    for task in range(1, TOTAL_TASKS + 1):
        text(draw, (x_for(task), top_2 + 12), str(task), 14, fill=MUTED, anchor="ma")

    # bottom panel: defects surfaced per task
    text(draw, (left, bot_1 - 30), "Defects surfaced per task (plan, test-strength and story defects)", 18, True)
    bar_peak = max([row["defects"] for row in rows] + [1])
    bar_width = 34
    draw.line([(left, bot_2), (right, bot_2)], fill=MUTED, width=1)
    text(draw, (left - 12, bot_2), "0", 13, fill=MUTED, anchor="rm")
    text(draw, (left - 12, bot_1), str(bar_peak), 13, fill=MUTED, anchor="rm")
    if bar_peak >= 2:
        text(draw, (left - 12, bot_2 - (bot_2 - bot_1) / bar_peak), "1", 13, fill=MUTED, anchor="rm")

    for task in range(1, TOTAL_TASKS + 1):
        matching = [row for row in rows if row["task"] == task]
        count = matching[0]["defects"] if matching else 0
        x = x_for(task)
        bar_height = (count / bar_peak) * (bot_2 - bot_1) if count else 0
        if count:
            draw.rectangle(
                [(x - bar_width / 2, bot_2 - bar_height), (x + bar_width / 2, bot_2)],
                fill=AMBER,
            )
            text(draw, (x, bot_2 - bar_height + 8), str(count), 14, True, (255, 255, 255), anchor="ma")
        text(draw, (x, bot_2 + 12), str(task), 13, fill=MUTED, anchor="ma")

    # footer
    if rows:
        last = rows[-1]
        text(
            draw,
            (left, height - 26),
            "latest: task %d at %s - %d passing, %d defects logged - %s"
            % (last["task"], last["commit"] or "?", last["tests"], sum(r["defects"] for r in rows), last["date"]),
            15,
            fill=MUTED,
        )

    image.save(PNG_PATH)
    return PNG_PATH


def render_markdown(rows):
    lines = [
        "# Test results",
        "",
        "Generated by `tools/testing_report.py` from `docs/testing-results.csv` - edit the CSV, not this file.",
        "",
        "One row per completed task: the cumulative passing count at that task's green HEAD, the RED run "
        "that preceded it, and how many defects the task surfaced.",
        "",
        "| Task | Date | Commit | Passing | RED run | Defects | Note |",
        "| ---: | :--- | :--- | ---: | :--- | ---: | :--- |",
    ]
    for row in rows:
        red = "-"
        if row["red_passed"] is not None or row["red_failed"] is not None:
            red = "%s passed / %s failed" % (
                "-" if row["red_passed"] is None else row["red_passed"],
                "-" if row["red_failed"] is None else row["red_failed"],
            )
        lines.append(
            "| %d | %s | `%s` | %d | %s | %d | %s |"
            % (row["task"], row["date"], row["commit"], row["tests"], red, row["defects"], row["note"])
        )
    if rows:
        lines += [
            "",
            "**%d tasks logged, %d passing tests at the latest HEAD, %d defects surfaced.**"
            % (len(rows), rows[-1]["tests"], sum(r["defects"] for r in rows)),
            "",
            "![Testing progress](testing-progress.png)",
            "",
        ]
    with io.open(MD_PATH, "w", encoding="utf-8", newline="\n") as handle:
        handle.write("\n".join(lines))
    return MD_PATH


def main():
    rows = load_rows()
    png = render(rows)
    md = render_markdown(rows)
    print("rows: %d" % len(rows))
    if rows:
        print("latest: task %d, %d passing" % (rows[-1]["task"], rows[-1]["tests"]))
    print("wrote %s" % png)
    print("wrote %s" % md)


if __name__ == "__main__":
    main()
