# Roadmap

| Step | Done when |
|---|---|
| Walls against listed monsters, `kite` and `around`, attack counting, move before expiry | ✅ Measured in the Zero lab (below) |
| Water footing and refused-cell memory | ✅ |
| Energy Coat, healing, Meteor Storm | Not the plugin's job: OpenKore's `useSelf_skill`, `useSelf_item`, `attackSkillSlot` |
| Renewal damage pool in the hit estimate | Only if a strong-hitting monster breaks walls before `hits` |

## Measured (Zero lab, Wizard 70/70, Ancient Golden Thief Bug at 120,000 of 1,200,000 HP)

OpenKore fought with Water Ball and Quagmire (`attackSkillSlot`), eventMacro
cast Lord of Vermilion on the boss for its eggs, safetyWall used `kite`,
water footing and the default `hits`.

| Kill | Boss hits landed / tried | Eggs hatched | Walls | Moves to a new wall |
|---|---|---|---|---|
| 55 s | 0 / 57 | 0 / 6 | 3 | at 14 and 9 attacks |

The first move came at 14 attacks instead of 9: a Water Ball volley locks the
caster for about 3 s, and the wall waits for it. A lower `hits` moves earlier.
