# Glossary

| Term | Meaning |
|---|---|
| **Safety Wall** (`MG_SAFETYWALL`) | Ground skill that blocks melee physical hits for whoever stands on its cell, until its hits (level + 1) or, in Renewal, its damage pool run out, or it expires (5 s × level). |
| **Listed monster** | A monster whose ID is in `safetyWall.txt`; the plugin acts only while one is within `distance`. |
| **Current wall** | My Safety Wall on the character's cell. |
| **New wall** | The next wall, cast on a neighboring cell before the current one gives out. |
| **Spent wall** | A wall that has taken its `hits` or has `secondsBeforeExpiry` left. |
| **Pattern** | Positioning strategy for a monster. `kite` moves away, `around` circles the monster, and `hold` stays within one short stretch of wall. |
| **Hold strip** | The selected standing cells along one straight face of a map wall. |
| **Hold anchor** | The designated starting cell for a hold position. |
| **Footing** | The condition a standing cell must meet: any walkable cell, or a water cell for Water Ball. |
| **Ledger** | Each wall's age and the attacks it has taken. |
| **Planner** | Decides the next wall or step from plain cells. Decides only. |
