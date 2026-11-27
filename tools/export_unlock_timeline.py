"""Exports Skunked_Master_Unlock_Timeline_Final.xlsx to resources/progression/unlock_timeline.json.

Usage: py tools/export_unlock_timeline.py <path-to-workbook>
Item IDs are canonical; display names are for presentation only.
"""
import json
import re
import sys

import openpyxl

ENTRY = re.compile(r"^\s*([A-Z]+-\d+)\s*\S\s*(.+?)\s*$")


def parse_entries(cell):
    if not cell:
        return []
    out = []
    for line in str(cell).splitlines():
        m = ENTRY.match(line)
        if m:
            out.append(m.group(1))
    return out


def main(path):
    wb = openpyxl.load_workbook(path, data_only=True)
    milestones = []
    for row in list(wb["Master Timeline"].iter_rows(values_only=True))[1:]:
        if row[0] is None:
            continue
        milestones.append({
            "points": int(row[0]),
            "rank": row[1],
            "relics": parse_entries(row[4]),
            "pegs": parse_entries(row[7]),
            "tokens": parse_entries(row[10]),
        })
    items = {}
    for row in list(wb["Item Catalog"].iter_rows(values_only=True))[1:]:
        if not row[0] or not row[1]:
            continue
        items[row[1]] = {
            "category": row[0].lower(),
            "name": row[2],
            "rarity": row[4],
            "unlock_points": int(row[5]),
        }
    out = {"milestones": milestones, "items": items}
    with open("resources/progression/unlock_timeline.json", "w", encoding="utf-8", newline="\n") as f:
        json.dump(out, f, indent=1, ensure_ascii=False)
        f.write("\n")
    print(len(milestones), "milestones;", len(items), "items")


if __name__ == "__main__":
    main(sys.argv[1])
