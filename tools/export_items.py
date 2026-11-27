"""Exports the Relics, Tokens and Pegs sheets of Skunked_Item_Design_Tracker_Final.xlsx to resources/progression/items.json.

Usage: py -X utf8 tools/export_items.py <path-to-tracker-workbook>
"""
import json
import re
import sys

import openpyxl

RARITIES = {"common": 0, "uncommon": 1, "rare": 2, "legendary": 3}


def clean(value):
    if value is None:
        return ""
    return re.sub(r"\s+", " ", str(value)).strip()


def price(value):
    match = re.search(r"\d+", clean(value))
    return int(match.group()) if match else None


def rows(ws, id_prefix):
    for row in ws.iter_rows(values_only=True):
        if row[0] and re.fullmatch(id_prefix + r"-\d+", str(row[0]).strip()):
            yield [clean(c) for c in row]


def main(path, out="resources/progression/items.json"):
    wb = openpyxl.load_workbook(path, data_only=True)
    items = {"relics": [], "tokens": [], "pegs": []}
    for r in rows(wb["Relics"], "REL"):
        items["relics"].append({
            "id": r[0], "name": r[1], "effect": r[2], "category": r[3], "rarity": RARITIES[r[4].lower()],
            "selection": r[5], "timing": r[6], "balance": r[7],
        })
    for r in rows(wb["Tokens"], "TOK"):
        items["tokens"].append({
            "id": r[0], "name": r[1], "effect": r[2], "target": r[3], "effect_type": r[4], "duration": r[5],
            "rarity": RARITIES[r[6].lower()], "price": price(r[7]), "requirements": r[8], "balance": r[9],
        })
    for r in rows(wb["Pegs"], "PEG"):
        items["pegs"].append({
            "id": r[0], "name": r[1], "effect": r[2], "trigger": r[3], "points": r[4], "conditions": r[5],
            "rarity": RARITIES[r[6].lower()], "price": price(r[7]), "synergies": r[8], "balance": r[9],
        })
    with open(out, "w", encoding="utf-8") as f:
        json.dump(items, f, indent=1, ensure_ascii=False)
    print({k: len(v) for k, v in items.items()})


if __name__ == "__main__":
    main(sys.argv[1])
