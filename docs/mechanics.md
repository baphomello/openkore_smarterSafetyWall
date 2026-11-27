# Mechanics

Facts the plugin relies on, with their source. Values marked *rAthena RE*
come from the rAthena Renewal database and may differ on Ragnarok Zero.
Replace them with Zero values once they are confirmed.

## Safety Wall (`MG_SAFETYWALL`)

| Fact | Value | Source |
|---|---|---|
| Hits blocked | skill level + 1 | rAthena RE `skill.cpp` (`val2 = skill_lv + 1`) |
| Durability pool (Renewal only) | 300 × level + 65 × (INT + base level) + max SP | rAthena RE `skill.cpp` |
| Duration | 5 s × level | rAthena RE `skill_db.yml` |
| Blocks | Melee physical only; magic and ranged pass | rAthena `battle.cpp` (`BF_SHORT`) |
| Misses consume it | No (zero damage is ignored first) | rAthena `battle.cpp` |
| Cast time, level 1 | 3.2 s variable + 0.8 s fixed, lower at higher levels | rAthena RE `skill_db.yml` |

## Energy Coat (`MG_ENERGYCOAT`)

| Fact | Value | Source |
|---|---|---|
| Fixed cast | 5 s | rAthena RE `skill_db.yml` |
| Duration | 300 s | rAthena RE `skill_db.yml` |

## Meteor Storm (`WZ_METEOR`)

| Fact | Value | Source |
|---|---|---|
| Cast | 6.3 s variable + 1.5 s fixed | rAthena RE `skill_db.yml` |
| After-cast delay | 1 s | rAthena RE `skill_db.yml` |
| Cooldown | 2.5 s at level 1, rising with level | rAthena RE `skill_db.yml` |

## General rules

- Unblocked damage interrupts a cast in progress, unless the skill or gear
  prevents it (for example, Phen Card).
- While the after-cast delay (`EFST_POSTDELAY`) runs, the server drops skill
  requests. OpenKore PR #4497 (open) makes OpenKore wait for it.

## Ragnarok Zero Global facts

| Fact | Value | Source |
|---|---|---|
| Base level cap | 80 | Project owner |
| Prontera Culvert boss | Ancient Golden Thief Bug (#3975), Lv 60, 1,200,000 HP, Insect, Fire 1, Large | rozerodb.com Memorial Dungeons |
| Orc's Memory boss | Fallen Orc Hero (#3901), Lv 70, 2,110,562 HP, Demi-Human, Earth 2, Large | rozerodb.com Memorial Dungeons |
| Orc's Memory mechanic | Shaman's Flowers (#3903) empower the boss while alive | rozerodb.com Memorial Dungeons |
| Ant Hell 1F (Maya) | Announced, no details yet | rozerodb.com Memorial Dungeons |

## Unknown on Zero (to confirm)

- Cast time formula and DEX/INT reduction.
- Safety Wall hits, durability pool and duration.
- Whether High Wizard exists at the level 80 cap.
- Vitata Card heal level and SP cost.

The client's own skill descriptions (in the GRF's Lua files) are the planned
source for these values.
