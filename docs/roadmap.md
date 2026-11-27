# Roadmap

Each milestone ends with a measured run against the local server.

| # | Milestone | Done when |
|---|---|---|
| M0 | Plugin skeleton | Loads, reloads and unloads cleanly; `mvpt status` works ✅ |
| M1 | Observer mode | `mvpt observe` logs each decision without acting ✅ (no safe-window estimate yet) |
| M2 | Basic act mode | Golden Thief Bug: Safety Wall, Quagmire, Lord of Vermilion on the eggs, Water Ball ✅. Meteor Storm, Vitata heal and Energy Coat upkeep still to do |
| M3 | Pre-placed Safety Wall | Spare wall next to the character while the boss is close; step in when the wall breaks or is about to expire ✅ |
| M4 | MVP skill reactions | Reacts to the MVP's casts that Safety Wall does not stop |
| M5 | Memorial profiles | Prontera Culvert ✅ (practice HP); Orc's Memory and Ant Hell 1F to do |

## Metrics per fight

- Time to kill the MVP.
- Damage taken and deaths.
- Eggs (or flowers) seen and hatched.
- Safety Walls cast, and their lifetimes.

## Measured (Zero lab, Wizard 70/70, practice HP 120,000 of 1,200,000)

| Map | Pattern | Kill | Hits landed / tried | Eggs hatched | SP spent |
|---|---|---|---|---|---|
| `1@sewb2` (water room) | kite | 45.3 s | 0 / 51 | 0 / 6 | 252 |
| `1@sewb2` (water room) | around | 42.5 s | 0 / 50 | 0 / 6 | 190 |

Full HP would take about ten times as long and more SP than the Wizard has:
SP recovery is the next gap.

## Lab

| Track | Purpose | State |
|---|---|---|
| Local rAthena + client (watched through X-Kore 1) | See the bot play and give feedback | Working (`rathena` fork, branch `zero-lab`) |
| Ragnarok Zero Global data | Boss stats, skills, maps and memorial rules | Partly collected; see [mechanics](mechanics.md) |
