# openkore-safetyWall

An [OpenKore](https://github.com/OpenKore/openkore) plugin that keeps a Mage
or Wizard on Safety Walls while fighting a strong melee monster: a boss, a
miniboss or anything that hits hard. OpenKore still does the fighting
(attacks, skills, chasing, healing); the plugin only adds what OpenKore does
not do by itself:

- puts a Safety Wall under the character when a listed monster comes within
  reach, and waits for a usable wall before OpenKore initiates combat;
- keeps the character on its wall while a listed monster is within reach
  (OpenKore would walk off it to get in range); farther away OpenKore may
  still walk up to the monster, since a passive one never comes on its own;
- counts the attacks each wall takes;
- blocks OpenKore's locking skills (Water Ball by default: no casting or
  walking until its volley ends) unless the wall underneath holds out
  through the longest lock seen so far and the step after it;
- prepares the next wall when the current one reaches half its duration
  or half its hit budget, whichever comes first, and steps onto it when
  the current wall is about to give out;
- uses each monster's pattern to step away (`kite`), circle it (`around`),
  or stay within a fixed stretch of map wall (`hold`);
- optionally stands only on water cells, for Water Ball, and remembers cells
  the server refused Water Ball on.

## Install

Clone into OpenKore's `plugins` folder:

```sh
cd openkore/plugins
git clone https://github.com/baphomello/openkore-safetyWall.git safetyWall
```

OpenKore loads `plugins/safetyWall/safetyWall.pl` at startup. With
`loadPlugins 2`, add `safetyWall` to `loadPlugins_list` in `control/sys.txt`.

## Settings

`safetyWall.txt` in the plugin folder, in OpenKore's config syntax:

```
pattern kite
footing water
distance 9
secondsBeforeExpiry 4
level
guard WZ_WATERBALL

monster 3975 {
	pattern hold
	hits 11
}
```

| Key | Meaning | Default |
|---|---|---|
| `pattern` | Default for monster blocks that omit `pattern` | `kite` |
| `monster <ID> { pattern ... }` | `kite` steps away from the monster. `around` circles it. `hold` uses a fixed strip along a map wall. | global `pattern` |
| `holdCells` | Maximum length of a monster's hold strip. Use `1` for in-place renewal. | `5` |
| `wallDistance` | Maximum distance in cells from a straight map wall for `hold`. `1` requires an adjacent cell. `0` allows renewal away from a map wall. | `0` |
| `holdAnchor` | Exact starting cell for `hold` in `x y` form. Use the coordinates of a walkable cell on the encounter map. | nearest eligible position |
| `footing` | `water`: stand only on water cells. Empty: any walkable cell | any |
| `monster <ID> { preferWater N }` | With `around`, set `1` to favor cells with more water in the surrounding 5 x 5 area. Combine with `footing water` to require the standing cell itself to be water. | `0` |
| `distance` | A listed monster this close (cells) brings the walls up | 9 (cast range) |
| `secondsBeforeExpiry` | Move to a new wall when the current one has this many seconds left | 4 |
| `level` | Safety Wall level | learned level |
| `guard` | Skills (comma separated) OpenKore's `attackSkillSlot` may use only while the wall holds out through one more lock and the step | `WZ_WATERBALL` |
| `monster <ID> { hits N }` | Manual attack budget for a Safety Wall against that monster. Use the ID reported by OpenKore. | Safety Wall level + 1 (11 at level 10) |

The planner reserves time and attacks for the step to the next wall. It
checks a guarded skill against the longest recent lock measured for that
skill, including any volley, and reserves time for a Safety Wall cast when
a replacement is still needed.

The server does not say when a wall blocks a hit: a blocked hit and a dodge
look the same. So `hits` counts every attack received on the wall; raise it
for a monster that misses a lot.

`hold` keeps the same strip while the target is in the encounter. It prepares
replacements within the strip and moves onto a confirmed wall when the current
one is running out. Automatic selection uses the nearest eligible position.
A configured `holdAnchor` takes priority and is required to satisfy footing
and `wallDistance`. An invalid anchor leaves `hold` waiting for that position.
The strip needs three cells by default. With `holdCells 1` or `2`, the chosen
number is enough. With a shorter strip, `hold` renews in place on an eligible
cell. The global `wallHug 1` option restricts the standing cells used by
`kite` and `around`.

The wall needs a Blue Gemstone and its SP; without them the plugin still
steps onto walls already up, but casts none.

## What stays with OpenKore

Use the usual OpenKore settings for the rest, for example:

```
attackAuto 2
attackSkillSlot WZ_WATERBALL {
	lvl 5
	dist 8
	maxDist 9
}
attackSkillSlot WZ_QUAGMIRE {
	lvl 5
	dist 8
	maxDist 9
	target_whenNotGround Quagmire
}
```

Without `dist`, OpenKore walks to melee range to cast. Instance mechanics
(for example Lord of Vermilion on a boss while its eggs are around) fit
[eventMacro](https://github.com/OpenKore/openkore/tree/master/plugins/eventMacro).
Skills cast from a macro do not go through OpenKore's blocks, so the plugin
publishes `$SafetyWall::Plugin::wallCovers` (true when the wall under the
character holds out through a lock, or no listed monster is in sight) for an
`Eval` condition:

```
automacro bossEggs {
	MobNear /^Ancient Golden Thief Bu/
	MobNearDist /^Ancient Thief Bug Egg/ <= 12
	CurrentSP >= 100
	Eval $SafetyWall::Plugin::wallCovers
	exclusive 1
	timeout 3
	call {
		do sl WZ_VERMILION &arg("$.MobNearLastPos", 1) &arg("$.MobNearLastPos", 2) 10
	}
}
```

## Development

- Conventions: [AGENTS.md](AGENTS.md); vocabulary: [GLOSSARY.md](GLOSSARY.md)
- Design: [docs/architecture.md](docs/architecture.md); facts and sources: [docs/mechanics.md](docs/mechanics.md)
- Tests: `prove -I. t` (or `perl t/<file>.t`) with OpenKore's Perl

## License

Private repository. All rights reserved.
