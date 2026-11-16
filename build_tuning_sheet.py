"""Builds the meta-progression tuning workbook (live formulas, not baked numbers)."""

from openpyxl import Workbook
from openpyxl.styles import Font, PatternFill, Alignment
from openpyxl.utils import get_column_letter

# tier, kind, per-level value.  kind: percent -> stored as decimal, flat/count -> plain number
STATS = [
    ("Damage",          "C", "percent", 0.05),
    ("Critical Damage", "C", "percent", 0.10),
    ("Cast Speed",      "C", "percent", 0.05),
    ("Ability Size",    "C", "percent", 0.05),
    ("Critical Chance", "C", "percent", 0.01),
    ("Luck",            "C", "percent", 0.04),
    ("Reroll",          "C", "count",   1),
    ("Banish",          "C", "count",   1),
    ("Max HP",          "B", "percent", 0.06),
    ("Armour",          "B", "flat",    2),
    ("Regen",           "B", "flat",    0.5),
    ("Move Speed",      "B", "percent", 0.025),
    ("Dodge",           "B", "percent", 0.015),
    ("Revive Charges",  "B", "count",   0.5),
    ("Pickup Range",    "A", "percent", 0.06),
    ("Exp Gain",        "A", "percent", 0.05),
    ("Bounty",          "A", "percent", 0.05),
    ("Lock",            "A", "count",   1),
    ("Revive Speed",    "A", "percent", 0.08),
    ("Revive AoE",      "A", "percent", 0.06),
]

HEADER_FILL = PatternFill("solid", fgColor="1F2937")
HEADER_FONT = Font(bold=True, color="FFFFFF", size=10)
INPUT_FILL = PatternFill("solid", fgColor="FFF2CC")
BAND_FILL = PatternFill("solid", fgColor="F3F4F6")
TITLE_FONT = Font(bold=True, size=14, color="111827")
NOTE_FONT = Font(italic=True, size=9, color="6B7280")

wb = Workbook()
ws = wb.active
ws.title = "Meta shop"

ws["A1"] = "Meta progression — 20 stats x 10 levels"
ws["A1"].font = TITLE_FONT
ws["A2"] = "Linear bonus, exponential cost. Edit the yellow cells; every cost, total and the power check update."
ws["A2"].font = NOTE_FONT

# ---- settings block -------------------------------------------------
ws["A4"] = "Cost ratio per level"
ws["B4"] = 1.5
ws["A5"] = "Tier A base (utility)"
ws["B5"] = 60
ws["A6"] = "Tier B base (defence)"
ws["B6"] = 90
ws["A7"] = "Tier C base (offence)"
ws["B7"] = 130
for r in range(4, 8):
    ws[f"A{r}"].font = Font(bold=True, size=10)
    ws[f"B{r}"].fill = INPUT_FILL
    ws[f"B{r}"].alignment = Alignment(horizontal="center")

# ---- header row -----------------------------------------------------
HEADER_ROW = 9
cols = ["Stat", "Tier", "Unit", "Per level", "At 10"]
for i, name in enumerate(cols, start=1):
    ws.cell(row=HEADER_ROW, column=i, value=name)
for i in range(10, 20):
    ws.cell(row=HEADER_ROW, column=i, value=f"Cost {i - 9}")
ws.cell(row=HEADER_ROW, column=20, value="Total")
for c in range(1, 21):
    cell = ws.cell(row=HEADER_ROW, column=c)
    cell.fill = HEADER_FILL
    cell.font = HEADER_FONT
    cell.alignment = Alignment(horizontal="center", vertical="center", wrap_text=True)

# ---- data rows ------------------------------------------------------
FIRST = 10
for idx, (name, tier, kind, per) in enumerate(STATS):
    r = FIRST + idx
    ws.cell(row=r, column=1, value=name).font = Font(bold=True, size=10)
    ws.cell(row=r, column=2, value=tier).alignment = Alignment(horizontal="center")
    ws.cell(row=r, column=3, value="% bonus" if kind == "percent" else "flat")
    d = ws.cell(row=r, column=4, value=per)
    d.fill = INPUT_FILL
    d.alignment = Alignment(horizontal="center")
    if kind == "percent":
        d.number_format = "0.0%"
        ws.cell(row=r, column=5, value=f"=D{r}*10").number_format = "0.0%"
    else:
        d.number_format = "0.0"
        ws.cell(row=r, column=5, value=f"=D{r}*10").number_format = "0.0"
    ws.cell(row=r, column=5).alignment = Alignment(horizontal="center")

    base = f'IF($B{r}="A",$B$5,IF($B{r}="B",$B$6,$B$7))'
    for n in range(10):
        col = 6 + n
        cell = ws.cell(row=r, column=col)
        cell.value = f"=ROUND({base}*$B$4^{n},0)"
        cell.number_format = "#,##0"
        cell.alignment = Alignment(horizontal="right")
    tot = ws.cell(row=r, column=20, value=f"=SUM(F{r}:O{r})")
    tot.number_format = "#,##0"
    tot.font = Font(bold=True, size=10)

    if idx % 2 == 1:
        for c in range(1, 21):
            ws.cell(row=r, column=c).fill = BAND_FILL

LAST = FIRST + len(STATS) - 1
total_row = LAST + 2
ws.cell(row=total_row, column=1, value="Whole shop").font = Font(bold=True, size=11)
t = ws.cell(row=total_row, column=20, value=f"=SUM(T{FIRST}:T{LAST})")
t.font = Font(bold=True, size=11, color="B91C1C")
t.number_format = "#,##0"

ws.cell(row=total_row + 1, column=1, value="Gold per run (assumption)").font = Font(size=10)
ws.cell(row=total_row + 1, column=2, value=500).fill = INPUT_FILL
ws.cell(row=total_row + 1, column=2).alignment = Alignment(horizontal="center")
ws.cell(row=total_row + 2, column=1, value="Runs to buy everything").font = Font(size=10)
ws.cell(row=total_row + 2, column=2, value=f"=ROUND(T{total_row}/B{total_row + 1},0)").number_format = "#,##0"
ws.cell(row=total_row + 3, column=1, value="Hours at 15 min/run").font = Font(size=10)
ws.cell(row=total_row + 3, column=2, value=f"=ROUND(B{total_row + 2}*15/60,1)").number_format = "0.0"

ws.freeze_panes = "C10"
widths = {"A": 20, "B": 6, "C": 9, "D": 10, "E": 9}
for k, v in widths.items():
    ws.column_dimensions[k].width = v
for n in range(6, 20):
    ws.column_dimensions[get_column_letter(n)].width = 8
ws.column_dimensions["T"].width = 11

# ---- power check ----------------------------------------------------
pc = wb.create_sheet("Power check")
pc["A1"] = "What a fully unlocked offence tier actually buys"
pc["A1"].font = TITLE_FONT
pc["A2"] = "Pulls live from the Meta shop sheet. Assumes no in-run cards."
pc["A2"].font = NOTE_FONT

rows = [
    ("Base crit chance", 0.05, "0.0%", True),
    ("Base crit damage bonus", 0.5, "0.0%", True),
    ("Damage from shop", "='Meta shop'!E10", "0.0%", False),
    ("Cast speed from shop", "='Meta shop'!E12", "0.0%", False),
    ("Crit chance from shop", "='Meta shop'!E14", "0.0%", False),
    ("Crit damage from shop", "='Meta shop'!E11", "0.0%", False),
]
for i, (label, val, fmt, editable) in enumerate(rows, start=4):
    pc.cell(row=i, column=1, value=label).font = Font(size=10)
    c = pc.cell(row=i, column=2, value=val)
    c.number_format = fmt
    c.alignment = Alignment(horizontal="center")
    if editable:
        c.fill = INPUT_FILL

pc["A11"] = "Effective DPS multiplier"
pc["A11"].font = Font(bold=True, size=11)
m = pc["B11"]
m.value = "=(1+B6)*(1+B7)*((1+(B4+B8)*(B5+B9))/(1+B4*B5))"
m.number_format = "0.00x"
m.font = Font(bold=True, size=12, color="B91C1C")
m.alignment = Alignment(horizontal="center")

pc["A13"] = "Rule of thumb: keep this under ~3x, or the meta shop starts playing the game instead of the player."
pc["A13"].font = NOTE_FONT
pc.column_dimensions["A"].width = 34
pc.column_dimensions["B"].width = 14

# ---- notes ----------------------------------------------------------
nt = wb.create_sheet("Open questions")
nt["A1"] = "Unresolved in the numbers"
nt["A1"].font = TITLE_FONT
notes = [
    ("Ability Size: radius or area?", "If Ability Size scales radius, +50% is +125% covered ground. If it scales area, +50% is only +22% reach. The per-level value must change to match."),
    ("Crit Chance at 1%/level", "Tier C pricing for +10% total makes it the worst purchase in the shop. Either move it to Tier B or raise it to 1.5%."),
    ("Reroll / Banish at 10 each", "Ten rerolls turns a 3-card choice into browsing a catalogue. Suggested cap: 5 each, +1 every two levels."),
    ("Revive Charges at 0.5/level", "Displays as halves until level 2. Consider +1 every two levels so the number is always whole."),
    ("Gold per run", "The whole shop costs ~220k. Set the run payout so the grind matches the intended hours, then scale every base cost together."),
]
r = 3
for head, body in notes:
    nt.cell(row=r, column=1, value=head).font = Font(bold=True, size=10)
    nt.cell(row=r + 1, column=1, value=body).font = Font(size=10)
    nt.cell(row=r + 1, column=1).alignment = Alignment(wrap_text=True, vertical="top")
    nt.row_dimensions[r + 1].height = 30
    r += 3
nt.column_dimensions["A"].width = 118

wb.save(r"D:\Deepseek Workspaces\horde survival\meta-progression-tuning.xlsx")
print("written")
