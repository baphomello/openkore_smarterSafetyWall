# openkore-safetyWall

An [OpenKore](https://github.com/OpenKore/openkore) plugin that keeps a Mage
or Wizard on Safety Walls while fighting a strong melee monster: a boss, a
miniboss or anything that hits hard. OpenKore still does the fighting
(attacks, skills, chasing, healing); the plugin only adds what OpenKore does
not do by itself:

- puts a Safety Wall under the character when a listed monster comes close;
- counts the attacks each wall takes;
- before the wall gives out (too many attacks, or about to expire) casts the
  next wall on the path and steps onto it while the old one still holds;
- picks that path by pattern: along the map's walls (`kite`) or around the
  monster (`around`);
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
distance 2
secondsBeforeExpiry 4
level

monster 3975 {
	hits 9
}
```

| Key | Meaning | Default |
|---|---|---|
| `pattern` | `kite`: the next wall goes on a cell touching a map wall when there is one, the farthest from the monster. `around`: on a cell next to the monster, so the fight stays in place | `kite` |
| `footing` | `water`: stand only on water cells. Empty: any walkable cell | any |
| `distance` | A listed monster this close (cells) brings the walls up | 2 |
| `secondsBeforeExpiry` | Move to a new wall when the current one has this many seconds left | 4 |
| `level` | Safety Wall level | learned level |
| `monster <ID> { hits N }` | The plugin acts only against these monster IDs. `hits`: attacks a wall takes before the next wall and the move | every attack counts as a hit: level + 1 − 2 (9 at level 10) |

The server does not say when a wall blocks a hit: a blocked hit and a dodge
look the same. So `hits` counts every attack received on the wall; raise it
for a monster that misses a lot.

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
[eventMacro](https://github.com/OpenKore/openkore/tree/master/plugins/eventMacro):

```
automacro bossEggs {
	MobNear /^Ancient Golden Thief Bu/
	MobNearDist /^Ancient Thief Bug Egg/ <= 12
	CurrentSP >= 100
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
