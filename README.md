<p align="center">
  <img src="assets/safety-wall-mascot.webp" width="180"
       alt="Mage mascot with cross-shaped pupils and a violet Safety Wall forming at their feet">
</p>

<h1 align="center">Smarter Safety Wall</h1>

An [OpenKore](https://github.com/OpenKore/openkore) plugin for characters that
can cast Safety Wall (`MG_SAFETYWALL`). It places walls against configured
monsters, estimates when protection will run out, and moves the character
onto a confirmed replacement. OpenKore handles targeting, combat, healing, and
buffs.

Choose `kite` to move away from a monster, `around` to move near it, or `hold`
to stay on a fixed cell or a short stretch along a map wall. Set a pattern and
attack budget per monster. The beta supports solo wall management.

## Requirements

- OpenKore at [commit `1c49aede4`](https://github.com/OpenKore/openkore/commit/1c49aede4f6132cf40e272c1d7859c3b0c512eee) or newer.
- Perl 5.12 or newer and a character that has learned Safety Wall.

OpenKore versions with [PR #4639](https://github.com/OpenKore/openkore/pull/4639)
use native attack deferral; older supported versions use the plugin's fallback.

## Quick start

1. Clone the repository into OpenKore's `plugins` directory.

   ```sh
   cd openkore/plugins
   git clone https://github.com/baphomello/openkore_smarterSafetyWall.git smarterSafetyWall
   ```

2. Enable `smarterSafetyWall` in `control/sys.txt`. With `loadPlugins 2`,
   append `smarterSafetyWall` to the comma-separated `loadPlugins_list`.
3. Copy `plugins/smarterSafetyWall/smarterSafetyWall.example.txt` to
   `smarterSafetyWall.txt` in the active control folder. This is normally
   `control/` or the folder selected by `--control`. Use the numeric ID
   from the `ID` column of OpenKore's `ml` command in your monster block.

   ```text
   monster 1234 {
       pattern around
   }
   ```

   An omitted `hits` uses the cast Safety Wall level plus one.
4. Start OpenKore with enough SP and Blue Gemstones to cast Safety Wall.
   Apply settings edits with `plugin reload smarterSafetyWall`.

For an existing settings file, see the
[migration instructions](docs/configuration.md#migrating-existing-settings).

## Documentation

| Guide | What it covers |
| --- | --- |
| [Configuration](docs/configuration.md) | Global settings, monster profiles, placement examples, and integration with OpenKore combat and eventMacro |
| [Troubleshooting](docs/troubleshooting.md) | Loading, casting, stepping, water placement, and guarded skills |
| [Mechanics](docs/mechanics.md) | The protection model, sources, and the limits of packet-based estimates |
| [Glossary](GLOSSARY.md) | Terms for protection, movement, and skill timing |
| [Architecture](docs/architecture.md) | Module responsibilities, the planning loop, and OpenKore integration |
| [Development plan](docs/roadmap.md) | Planned improvements |
| [Validation](docs/validation.md) | Recorded tests and lab measurements |
| [Contributing](CONTRIBUTING.md) | How to report bugs, propose changes, and submit patches |
| [Code of Conduct](CODE_OF_CONDUCT.md) | Community expectations and conduct reports |
| [Security](SECURITY.md) | Supported code and private vulnerability reporting |
| [Changelog](CHANGELOG.md) | Released and unreleased changes |

## Example

<p align="center">
  <img src="assets/smarter-safety-wall.gif" alt="Smarter Safety Wall in action">
</p>

## License

Copyright (C) 2026 Baphomello. Contributions are credited in the Git history.
Smarter Safety Wall is licensed under the [GNU General Public License version 2](LICENSE).
Keep the existing copyright and license notices when redistributing copies.
