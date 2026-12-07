# Configuration

[Back to the README](../README.md)

Edit `control/smarterSafetyWall.txt` and apply changes with
`plugin reload smarterSafetyWall`. Put global settings at the top level. Add one
`monster` block per numeric ID. Use `ml` in OpenKore to find the
`ID` column. The `#` column is the current list number, which changes as
monsters enter and leave sight.

Reloading settings preserves the observations of walls still visible on the
same map. Restart OpenKore after updating the plugin's Perl modules.

## Migrating existing settings

1. Save a copy of your existing `plugins/smarterSafetyWall/smarterSafetyWall.txt`
   or `safetyWall.txt` before updating.
2. Copy its settings to `smarterSafetyWall.txt` in the active OpenKore
   control folder. OpenKore searches configured control folders in order.
3. If upgrading from `safetyWall`, rename its entries in `loadPlugins_list`
   or `skipPlugins_list` in `control/sys.txt` to `smarterSafetyWall`.
4. Start OpenKore, or reload the plugin if you only moved its settings file.

The active control file takes priority. During migration, an existing
`smarterSafetyWall.txt` beside the plugin still loads with a console message
showing where to move it. The console identifies invalid settings by name
and, where applicable, by monster ID.
Keep one installed copy of the plugin.

## Global settings

| Key | Default | Behavior |
| --- | --- | --- |
| `pattern` | `kite` | Placement pattern for monster blocks that omit their own `pattern`. |
| `distance` | `9` | Distance in cells at which a listed monster activates wall placement. |
| `footing` | Any walkable cell | Set `water` to require water for ordinary standing cells. |
| `wallHug` | `0` | Set `1` to require suitable straight map walls for ordinary placement and check the direction of knockback for long casts. |
| `secondsBeforeExpiry` | `4` | Extra seconds reserved beyond the step when judging a `kite` or `around` wall's expiration. |
| `spareHits` | `2` | Extra attacks reserved beyond the expected attacks during the step. |
| `level` | Learned level | Safety Wall level to request, capped at the character's learned level. |
| `guard` | `WZ_WATERBALL` | Comma-separated skill handles that need enough protection for their cast or volley. Use `none` to disable the coverage check. |
| `bypassSkills` | `MG_COLDBOLT, MG_FIREBOLT, MG_LIGHTNINGBOLT` | Incoming skills known to bypass Safety Wall. They do not count toward its attack or damage budget. A custom list replaces the default; use `none` for conservative handling of every skill. |
| `gemstone` | `auto` | Checks for Blue Gemstones and recognizes Into the Abyss. Use `none` when equipment or server rules waive the reagent. |
| `recovery` | `return` | When displaced, prefer a confirmed wall (`return`), cast underfoot (`cast`), or compare estimated times (`auto`). |

The beta supports solo wall management. See [Mechanics](mechanics.md) for
behavior on another caster's Safety Wall.

Only list a skill in `bypassSkills` when your server's rules establish that
its damage cannot consume Safety Wall. OpenKore does not provide the damage
type of every incoming skill, and servers may customize skills. Unlisted
skills remain conservative wall observations.

## Known skill locks

Use a `skillLock` block when you know a skill's minimum action-lock duration
for your character and server. The value applies before the first observation;
longer measured locks still take precedence. Without a block, an unmeasured
skill uses four seconds.

```text
skillLock WZ_STORMGUST {
    seconds 12
}
```

Use the OpenKore skill handle and a positive duration in seconds. A block for
`MG_SAFETYWALL` also informs wall confirmation and recovery decisions. The
guard additionally respects a slot's OpenKore `minCastTime` when it is longer.
Review these values when equipment, statuses, or server rules change.

## Monster profiles

| Key | Default | Behavior |
| --- | --- | --- |
| `pattern` | Global `pattern` | `kite` picks a nearby cell farther from the monster. `around` steps near it. `hold` stays in a strip along a wall or renews on a single cell. |
| `hits` | Wall level + 1 | Estimated incoming-attack budget for this monster; it can exceed the server's hit limit when many attacks miss. Simultaneous attackers can reduce the effective budget. |
| `preferWater` | `0` | With `around`, set `1` to favor cells with more water in their surrounding 5 × 5 area. |
| `holdCells` | `5` | Maximum length of a `hold` strip. Use `1` to stay in one cell. |
| `wallDistance` | `0` | Maximum distance from a map wall for `hold`. `0` disables the distance check. `1` requires an adjacent cell. |
| `holdAnchor` | Automatic | Exact starting cell for `hold`, written as `x y`. |
| `damage`, `skillDamage` | Observed damage | Optional lower bounds for normal-attack and skill damage estimates in `hold`. Larger observed values take precedence. |
| `recovery` | Global `recovery` | Override the recovery choice for this monster. |

During an ordinary replacement, the second wall becomes eligible after
half the current wall's duration or attack budget, whichever comes first.
The plugin usually waits until protection is running low before stepping.
See [how the budget is estimated](mechanics.md#how-the-plugin-estimates-protection)
when tuning `hits`.

If a wall or protective step is unavailable, OpenKore resumes its own
combat decisions. Rejected or overdue requests have a short retry delay.
An explicit `holdAnchor` or `wallDistance` still applies to the plugin's
placement decisions.

## Placement examples

These IDs and coordinates illustrate the syntax. Use the monster IDs and
walkable map coordinates for your own encounters.

```text
pattern kite

monster 1234 {
    hits 16
}

monster 1235 {
    pattern hold
    holdCells 4
    wallDistance 1
    holdAnchor 120 75
    recovery auto
}
```

Automatic `hold` selects a nearby eligible strip before combat. A configured
`holdAnchor` takes priority and needs to satisfy the map, distance, and
footing checks. The plugin stays at the anchor if the surrounding strip is
too short. Without an anchor, a strip shorter than three cells falls back to
renewing the wall in place on an eligible cell. A smaller explicit
`holdCells` value uses that smaller minimum.

During an engagement, recovery considers confirmed, usable owned walls. A
preferred option falls back to the other when unavailable. Casting requires
resources and an eligible standing cell; returning requires a direct, clear
path, an unoccupied destination, and a wall expected to last until arrival. Existing
footing, `holdAnchor`, and `wallDistance` rules apply. If neither option is
available, the planner may seek a compatible cell or yield to OpenKore. See
[Mechanics](mechanics.md) for the timing estimates.

The normal halfway threshold for preparing a replacement applies while the
character remains on the current wall. After displacement, a recovery cast
can be requested immediately.

### Water placement

```text
footing water

monster 1236 {
    pattern around
    preferWater 1
}
```

`footing water` requires water for ordinary standing cells. `preferWater 1`
ranks candidates by how much water surrounds them. Use either setting on its
own, or combine them to require and favor water. If a wall is spent,
`kite` and `around` can choose a nearby dry cell when water offers no
replacement.

## Combat setup

Use `control/config.txt` for attack skills, buffs, healing, and other
combat decisions. Give attack skills a suitable `dist` and `maxDist` so
OpenKore can cast from the protection already in place. For example, a
character using Water Ball could add:

```text
attackSkillSlot WZ_WATERBALL {
    lvl 5
    dist 8
    maxDist 9
    monsters 1236
    whenWater 1
}
```

Keep the monster ID consistent with its wall profile. For a skill with a
long cast or volley, add its handle to `guard` in `smarterSafetyWall.txt`. The
coverage check applies to OpenKore's `attackSkillSlot`, `attackComboSlot`,
and `useSelf_skill` blocks during an engagement when the plugin can provide
protection. OpenKore can choose unguarded self skills during a defensive step
and finishes processing skills it has already sent.

See [Mechanics](mechanics.md#how-the-plugin-estimates-protection) for deferred
approaches and interrupted steps.

### eventMacro integration

For a Lord of Vermilion macro, use
`Eval SafetyWall::Plugin::covers('WZ_VERMILION')` as a condition. Supply the
OpenKore handle when checking a different skill. Choose macro actions and
encounter objectives in your own
[eventMacro configuration](https://github.com/OpenKore/openkore/tree/master/plugins/eventMacro).
The condition is evaluated when the macro checks it. The `sl` command
schedules a separate task, so coverage can change before the cast starts.
