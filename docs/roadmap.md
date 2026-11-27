# Roadmap

Each milestone ends with a measured run against the local server.

| # | Milestone | Done when |
|---|---|---|
| M0 | Plugin skeleton | Loads, reloads and unloads cleanly; `mvpt status` works ✅ |
| M1 | Observer mode | Prints the safe window and the action it would choose, without acting |
| M2 | Basic act mode | Safety Wall under the character, Meteor Storm only inside the safe window, Vitata heal, Energy Coat upkeep |
| M3 | Pre-placed Safety Wall | Places the next wall on a free neighbor cell before the current one breaks, then steps in |
| M4 | MVP skill reactions | Reacts to the MVP's casts that Safety Wall does not stop |
| M5 | Memorial profiles | Tuned behavior for Prontera Culvert, Orc's Memory and Ant Hell 1F |

## Metrics per fight

- Time to kill the MVP.
- Damage taken and deaths.
- Meteor Storms completed vs interrupted.
- Safety Walls cast while being hit.

## Lab

| Track | Purpose | State |
|---|---|---|
| Local rAthena + client (watched through X-Kore) | See the bot play and give feedback | To decide |
| Ragnarok Zero Global data | Boss stats, skills and memorial rules | Partly collected; see [mechanics](mechanics.md) |
