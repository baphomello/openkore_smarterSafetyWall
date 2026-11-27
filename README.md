# openkore-mvpTactician

An [OpenKore](https://github.com/OpenKore/openkore) plugin that makes Wizard
characters fight MVPs the way a careful player does: stand on Safety Wall,
keep Energy Coat up, and spend each safe window on the action that fits in
it — Meteor Storm, a Vitata Card heal, a rebuff, or the next Safety Wall.

The target is a local, offline **Ragnarok Zero Global** setup (base level
cap 80) and its Memorial Dungeons: Prontera Culvert (Ancient Golden Thief
Bug), Orc's Memory (Fallen Orc Hero) and Ant Hell 1F (Maya).

> **Status: pre-alpha.** The Golden Thief Bug fight (Prontera Culvert) runs:
> Safety Walls, Quagmire, Lord of Vermilion on the eggs and Water Ball. The
> other memorials and the safe-window planner are still to do. See the
> [roadmap](docs/roadmap.md).

## How it decides

Formulas differ between Zero, Renewal and pre-Renewal, so the plugin does not
rely on them. It learns from what the server sends during the fight:

| It needs | It learns it from |
|---|---|
| How long my next cast takes | The cast time the server reports for my previous casts |
| How often the MVP swings and how often it hits | The MVP's attacks and misses |
| How much the Safety Wall still absorbs | Blocked hits and the MVP's average damage |

From those it estimates the **safe window**: how long the character can keep
casting before the Safety Wall breaks. It then picks the most valuable action
that fits. See [architecture](docs/architecture.md) and
[mechanics](docs/mechanics.md).

## Requirements

- OpenKore `master` (Perl 5.12 or later; Windows, Linux or macOS).
- No extra CPAN modules.

## Install

Clone this repository into OpenKore's `plugins` folder under the plugin name:

```sh
cd openkore/plugins
git clone git@github.com:baphomello/openkore-mvpTactician.git mvpTactician
```

OpenKore loads `plugins/mvpTactician/mvpTactician.pl` at startup. With
`loadPlugins 2`, add `mvpTactician` to `loadPlugins_list` in `control/sys.txt`.

## Usage

| Command | Effect |
|---|---|
| `mvpt start` | Fights the Golden Thief Bug until it dies or the character does |
| `mvpt observe` | Logs each decision it would take, without acting |
| `mvpt stop` | Stops and prints the fight summary |
| `mvpt status` | Shows the mode and the summary so far |

| Config key (`config.txt`) | Values | Default |
|---|---|---|
| `mvpt_pattern` | `kite`: walk along the map's walls away from the boss. `around`: circle the boss on the cells next to it | `kite` |

Change it at runtime with `conf -f mvpt_pattern around` (`-f` adds the key
when `config.txt` does not have it), then `mvpt start`. The character needs
Blue Gemstones for Safety Wall.

## Development

- Conventions for people and coding agents: [AGENTS.md](AGENTS.md)
- Vocabulary: [GLOSSARY.md](GLOSSARY.md)
- Tests: `prove -I. t` (or `perl t/<file>.t`) with OpenKore's Perl

## License

Private repository. All rights reserved.
