# Troubleshooting

[Back to the README](../README.md) · [Configuration](configuration.md)

## The plugin never activates

- Look for the `[smarterSafetyWall]` profile summary in the OpenKore console.
  Check the plugin directory and the `loadPlugins` settings in
  `control/sys.txt` if it is missing.
- Check `smarterSafetyWall.txt` in the active OpenKore control folder. The
  load message identifies the file or setting that needs attention. After
  editing the settings, run `plugin reload smarterSafetyWall`.
- Run `ml` with the monster visible and compare its `ID` against the
  profile. Check that the monster is within `distance`.

## The plugin says protection is unavailable

OpenKore can continue with its own routes and skills. Check the Safety Wall
resources and placement conditions described below. The plugin pauses
briefly before retrying a rejected or overdue request.

## The first wall never appears

Confirm the character has learned Safety Wall, has enough SP and Blue
Gemstones, and can cast the skill on the server. Check after-cast delay,
movement, and other skills still in progress. For example, a Water Ball
volley can keep the character busy after its initial cast ends. If your
server or equipment waives the reagent, check the `gemstone` setting.

Check the available standing cells. `footing water` requires water, and
`wallHug` needs a suitable straight wall segment. For `hold` with
`holdAnchor`, verify the anchor coordinates, the map, and `wallDistance`.

## The character steps too early or too late

The console gives a reason for each attempted placement or move. Confirm
that the replacement wall appears on the expected cell. A wall request
in the log is an attempt. The ground unit confirms the server placed it.
Safety Wall, Pneuma, and visible Land Protector units can prevent placement
on otherwise walkable cells. A rejected placement temporarily excludes its
cell while the planner looks for another.

Check `hits`, `spareHits`, and the incoming attack rate. The plugin accounts
for time and attacks before a step. When attacks often miss, a slightly
larger `hits` can match observed wall life better. When a wall breaks
early, reduce the estimate and compare the next attempt. Skill hits or
server-specific rules can shorten its life. Other observed attackers can make
the plugin use a lower effective budget than the selected monster's `hits`;
see [the protection estimates](mechanics.md#how-the-plugin-estimates-protection).

## A guarded attack keeps waiting

Check the OpenKore log for `Guard delayed`. After five seconds of repeated
coverage denials, the plugin logs the skill, its estimated action lock, and
the observed rate of incoming attacks. If the denials continue, each skill
reports at most once every five seconds.

The current wall must cover the cast or volley and leave time for any
required replacement or step. A confirmed replacement may let the plugin
step sooner. Sustained pressure can leave even a fresh wall with too little
coverage. OpenKore chooses the next skill using its combat settings and the
available coverage. If the skill keeps waiting without a warning, check its
range and other conditions in `attackSkillSlot`.

## An out-of-range target is skipped

OpenKore can pick a target already in reach while a protective wall is
available. The deferred target becomes eligible again when the character
reaches a new cell, the target moves, or the plugin can no longer provide
protection. Check the skill's `maxDist` and whether its meeting cell fits
the chosen pattern. A stationary `hold` stays on its chosen cell. See
[Combat setup](configuration.md#combat-setup).

## Water Ball gets few hits or fails to start

With `around`, enable `preferWater 1` in that monster's block to favor
more surrounding water. Use `footing water` to require a water cell for
the caster. Confirm that OpenKore's map data matches the cells recognized
by your server. A generic skill failure can have other causes. Repeated
failures only affect water preference temporarily; see [Water Ball](mechanics.md#water-ball).

See [Mechanics](mechanics.md) for how the footprint and action lock affect
Water Ball.
