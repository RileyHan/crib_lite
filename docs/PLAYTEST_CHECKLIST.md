# Playtest checklist

Source of truth: `docs/Skunked Item Tracker.xlsx` (5 decks, 6 relics, 30 pegs, 10 tokens).

## Run flow
- [ ] New run: pick each of the 5 decks; relic choices match the unlocked set.
- [ ] Win and lose an encounter; check payout, the shop, and the next encounter.
- [ ] Shop: pegs and tokens show tracker prices. Epic and Legendary items turn up now and then (weights 8 and 4).
- [ ] Relics are never for sale.

## Pegs (equip one at a time, then in combos)
- [ ] Bronze, Silver and Gold 15 / Pair / Run. Gold's mult is permanent across hands.
- [ ] PEG-011 to PEG-014 (Perfect 15, Double Trouble, Jackpot, Long Road).
- [ ] Phase-based pegs: Last Laugh, Rise and Fall (the decay is -1 per match). Strong Start fires once per encounter.
- [ ] PEG-016 to PEG-027, one at a time.
- [ ] PEG-028 That's Mine!: the offer appears once per hand, after pegging and before the show. Skipping works.
- [ ] PEG-029 All Or Nothing and PEG-030 Can You Share? (the least tested; the sim can't exercise them).

## Tokens
- [ ] The tray shows under the hand, only during a hand. Capacity is 2.
- [ ] Tokens grey out in phases where they don't apply.
- [ ] Cheat opens the scrollable deck list. Reaper works between hands.
- [ ] Time Reversal works only while pegging. Mine Now works only in the show.

## Relics
- [ ] REL-001 to REL-006 each do what the tracker says (Epic: REL-006 Please Play Again).

## Balance tool
`Godot --headless -s res://tools/sim_balance.gd` plays 40 AI rounds per peg and prints the average score against a no-peg baseline. It is a rough guide only: it does not cover tokens, relics, decisions or cross-round effects.
