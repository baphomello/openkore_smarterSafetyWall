# Mechanics

Facts the plugin relies on, with their source. *rAthena RE* values come from
the rAthena Renewal source and database; official servers may differ.

## Safety Wall (`MG_SAFETYWALL`)

| Fact | Value | Source |
|---|---|---|
| Hits blocked | level + 1 | rAthena RE `skill.cpp` (`val2 = skill_lv + 1`) |
| Damage pool (Renewal only) | 300 × level + 65 × (INT + base level) + max SP | rAthena RE `skill.cpp`; not modelled, the hit count runs out first at level 10 against ~700-damage hits |
| Duration | 5 s × level | rAthena RE `skill_db.yml`; level 10 measured 50 s in the Zero lab |
| Blocks | Melee physical only (`BF_SHORT`); magic and ranged pass | rAthena `battle.cpp` |
| Dodges | Do not use it up (zero damage returns before the wall check) | rAthena `battle.cpp` |
| Block vs dodge on the wire | Identical: damage 0, `dmotion` 0, type `DMG_NORMAL` | rAthena `battle.cpp` (`battle_calc_attack`) |
| Cost | 1 Blue Gemstone, 30-40 SP | rAthena RE `skill_db.yml` |

Because a block and a dodge look the same, the plugin counts every attack
received on a wall; `hits` per monster tunes how many it waits for.

## Water Ball (`WZ_WATERBALL`), for the water footing

| Fact | Value | Source |
|---|---|---|
| Needs | The caster on a water cell (or Deluge/Suiton); otherwise it fails with cause 0 | rAthena `skill.cpp` (`ST_WATER`); seen in the lab |
| Caster lock | Each ball renews the caster's act and walk delay (about 3 s for 20 balls); requests sent meanwhile are dropped, and OpenKore counts every ball as a finished cast | rAthena `skill.cpp`; seen in the lab |
| Level 5 footprint | 5 x 5 cells centered on the caster | rAthena `skill_db.yml`, Water Ball unit layout 2 |
| Water cells | OpenKore's shipped fields and rAthena's map cache disagree on some (about 15% on 1@pump); the server decides | Zero lab comparison |

## OpenKore behaviour the plugin works around

- `attackAuto 0` still fights back monsters that attack the character; `-1`
  turns that off (`Misc::getEffectiveAttackOnRoute`).
- A move task ends when the server accepts the move, not on arrival.
- `attackSkillSlot` without `dist` closes to melee range before casting.

## Lab

The Zero lab (rAthena fork `baphomello/rathena`, branch `zero-lab`,
`tools/zero-lab`) holds the setup used for the measurements in the roadmap.
