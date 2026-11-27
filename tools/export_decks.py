"""Exports the Deck roster (Sheet1) of Skunked_Item_Design_Tracker_Final.xlsx to resources/progression/decks.json.

Usage: py tools/export_decks.py <path-to-tracker-workbook>
"""
import json
import sys

import openpyxl


def main(path):
    wb = openpyxl.load_workbook(path, data_only=True)
    decks = []
    for row in list(wb["Sheet1"].iter_rows(values_only=True))[1:]:
        if not row[0]:
            continue
        decks.append({
            "id": row[0],
            "name": row[1],
            "effect": row[2],
            "composition": row[3],
            "unlock": row[4],
            "rarity": row[5],
        })
    with open("resources/progression/decks.json", "w", encoding="utf-8", newline="\n") as f:
        json.dump({"decks": decks}, f, indent=1, ensure_ascii=False)
        f.write("\n")
    print(len(decks), "decks")


if __name__ == "__main__":
    main(sys.argv[1])
