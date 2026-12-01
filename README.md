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
to stay on a short stretch along a map wall. Each monster can have its own
pattern and attack budget. The beta supports solo wall management.

## Requirements

- OpenKore at [commit `1c49aede4`](https://github.com/OpenKore/openkore/commit/1c49aede4f6132cf40e272c1d7859c3b0c512eee) or newer.
- Perl 5.12 or newer and a character that has learned Safety Wall.

## Quick start

1. Clone the repository into OpenKore's `plugins` directory.

   ```sh
   cd openkore/plugins
   git clone https://github.com/baphomello/openkore_smarterSafetyWall.git smarterSafetyWall
   ```

2. Enable `smarterSafetyWall` in `control/sys.txt`. With `loadPlugins 2`,
   append `smarterSafetyWall` to the comma-separated `loadPlugins_list`.
3. Copy `plugins/smarterSafetyWall/smarterSafetyWall.example.txt` to
   `control/smarterSafetyWall.txt`. If OpenKore uses `--control`, use the
   control folder for that profile. Replace the example monster ID with
   the value from the `ID` column of OpenKore's `ml` command.

   ```text
   monster 1234 {
       pattern around
   }
   ```

   Replace `1234` with the monster's ID. An omitted `hits` uses the cast
   Safety Wall level plus one as the attack budget.
4. Provide Safety Wall SP and Blue Gemstones, then start OpenKore. After
   editing the settings of a loaded plugin, run `plugin reload smarterSafetyWall`.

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
| [Development plan](docs/roadmap.md) | Validation status and planned improvements |
| [Contributing](AGENTS.md) | Code conventions and how to run the tests |
| [Changelog](CHANGELOG.md) | Changes available in development |

## License

Copyright (C) 2026 Baphomello. Contributions are credited in the Git history.
Smarter Safety Wall is licensed under the [GNU General Public License version 2](LICENSE).
Keep the existing copyright and license notices when redistributing copies.
