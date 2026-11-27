# Mechanics

Facts the plugin relies on, with their source. Values marked *rAthena RE*
come from the rAthena Renewal database and may differ on Ragnarok Zero.
Replace them with Zero values once they are confirmed.

## Safety Wall (`MG_SAFETYWALL`)

| Fact | Value | Source |
|---|---|---|
| Hits blocked | skill level + 1 | rAthena RE `skill.cpp` (`val2 = skill_lv + 1`) |
| Durability pool (Renewal only) | 300 × level + 65 × (INT + base level) + max SP | rAthena RE `skill.cpp` |
| Duration | 5 s × level | rAthena RE `skill_db.yml`; level 10 measured 50 s in the Zero lab |
| Blocks | Melee physical only; magic and ranged pass | rAthena `battle.cpp` (`BF_SHORT`) |
| Misses consume it | No (zero damage is ignored first) | rAthena `battle.cpp` |
| Cast time | 3.2 s variable + 0.8 s fixed at level 1, 0.32 s + 0.08 s at level 10 (same on Zero) | Zero client `skilldelaylist.lub`, rAthena RE `skill_db.yml` |

## Energy Coat (`MG_ENERGYCOAT`)

| Fact | Value | Source |
|---|---|---|
| Fixed cast | 2.5 s on Zero (5 s on Renewal) | Zero client `skilldelaylist.lub` |
| Duration | 300 s | rAthena RE `skill_db.yml` |

## Meteor Storm (`WZ_METEOR`)

| Fact | Value | Source |
|---|---|---|
| Cast | 4.8 s variable + 1.2 s fixed at every level | Zero client `skilldelaylist.lub`; measured 4714 ms with DEX 10, INT 18 in the Zero lab |
| After-cast delay | 0.3 s | same; measured |
| Cooldown | 2.5 s | same; measured |

## Water Ball (`WZ_WATERBALL`)

| Fact | Value | Source |
|---|---|---|
| Needs | The caster on a water cell (or Deluge/Suiton); otherwise it fails with cause 0 ("Basic") | rAthena `skill.cpp` (`ST_WATER`); seen in the lab |
| Balls | One per water cell in a 5×5 area at level 5, fired every 0.15 s | rAthena `skill.cpp`; 12 to 20 balls per cast in the lab |
| Caster lock | Each ball renews the caster's act delay and walk delay; skill requests sent meanwhile are dropped, but OpenKore counts every ball as a successful cast | rAthena `skill.cpp`; seen in the lab |
| Damage | About 800 per ball on the Golden Thief Bug (MATK of the lab Wizard) | Lab |

## Quagmire (`WZ_QUAGMIRE`)

| Fact | Value | Source |
|---|---|---|
| Area and duration | 5×5, 5 s × level | rAthena RE `skill_db.yml`; 25 s measured |
| Effect on monsters | AGI and DEX −10 % × level, slower walk and attack; bosses are not exempt | rAthena `status.cpp`, `status.yml` |
| Cost and timing on Zero | 25 SP, no cast, 0.3 s after-cast delay, 0.5 s cooldown | rAthena RE `skill_db.yml`; Zero client `skilldelaylist.lub` |

## Lord of Vermilion (`WZ_VERMILION`)

| Fact | Value | Source |
|---|---|---|
| Splash | 13×13 (radius 6) around the target cell | rAthena RE `skill_db.yml` |
| Against 1-damage monsters (plant mode) | 0 damage: rAthena divides the 1 damage by its hit count (−20) | rAthena `battle.cpp` (`DAMAGE_DIV_FIX`) |

## Maps

| Fact | Value | Source |
|---|---|---|
| Prontera Culvert memorial map | `1@sewb2` (Zero only; not in kRO or rAthena) | Zero client `mapInfo_enUS.lub`, `data.grf` |
| Ant Hell memorial map | `1@ant01` (Zero only) | same |
| Orc memorial map | Unconfirmed: Zero titles only `1@orcs`; classic Orc's Memory puts the Orc Hero on `2@orcs` | same; rAthena `npc/instances/OrcsMemory.txt` |
| Water cells | OpenKore's shipped fields and rAthena's map cache disagree on about 15 % of them (1@pump); the server decides, so the adapter remembers the cells where Water Ball failed | Lab |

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
| Golden Thief Bug eggs | Break to Lord of Vermilion cast on the boss | Project owner (Zero Global play) |
| Mage tree | Renewal Mage skills plus Earth Spike (5, needs Stone Curse 1) | Zero client `skillinfoz/skilltreeview.lub`, `skillinfolist.lub` |
| Wizard tree | Wizard skills plus Mystical Amplification (10), Stave Crasher (1), Napalm Vulcan (5), Soul Drain (10), Ganbantein (1), Gravitational Field (5) | same |
| Quest skills shown in the trees | Energy Coat (Mage), Sight Blaster (Wizard) | same (`Type = Quest`) |
| Job level caps | Novice 10, first class 50, second class 70 (69 skill points) | rozeroplanner.com (Zero Global v0.35.0 data) |
| Wizard job bonus at job 70 | STR +3, AGI +8, VIT +5, INT +17, DEX +9, LUK +3 | same; confirmed in the Zero lab |
| Status points | Same table as rAthena up to 99 (710 at base 70); raise cost 2..11 | same; rAthena `statpoint.yml` |
| Test character | Base/job 70/70, built from scratch | Project owner |

The Zero lab gives the server and the client copy these trees; the skills keep
their Renewal effects.

## Unknown on Zero (to confirm)

- Cast time formula and DEX/INT reduction.
- Safety Wall hits, durability pool and duration.
- Effects of the former High Wizard skills on a Zero Wizard.
- Vitata Card heal level and SP cost.

The client's own skill descriptions (in the GRF's Lua files) are the planned
source for these values.
