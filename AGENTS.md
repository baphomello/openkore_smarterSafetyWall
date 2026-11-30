# Working on Smarter Safety Wall

Read this before changing code. It applies to people and coding agents.
The [README](README.md) links to the user guides and
[architecture](docs/architecture.md).

## Layout

- `smarterSafetyWall.pl` and `smarterSafetyWall.txt` contain the entry point
  and sample settings.
- `SafetyWall/` contains the core modules. Inside it, `Kore/` adapts
  OpenKore actor data and `Planner/` implements placement and coverage
  decisions.
- `tests/` contains the Test::More suite and its fixtures.
- `docs/` contains the user guides and implementation notes.

The repository root is the folder cloned as `openkore/plugins/smarterSafetyWall`.
OpenKore loads `.pl` plugins up to one folder deep.

## Design rules

- Keep wall placement and defensive movement in the plugin. OpenKore
  handles attacking, chasing, healing, and buffs. Use eventMacro for
  instance mechanics.
- Pass plain state to planning and timing code. OpenKore actor state and
  queued actions go through the adapters under `SafetyWall::Kore`.
- Wait for the server's cast, volley, and movement locks. Queue wall
  actions above OpenKore's own tasks.
- Explain game rules and non-obvious planner constants in
  [Mechanics](docs/mechanics.md).

## Code style

- Support Perl 5.12 and use only core modules and modules bundled with
  OpenKore.
- Use `use strict; use warnings;` and tabs for indentation.
- Use clear names and comments that explain why a constraint exists.
- Use English for code, documentation, commits, and issues.

## Verification

Run `prove -I. tests` with OpenKore's Perl. Run an individual case with
`perl tests/<file>.t`. Cover edge cases and failures through the relevant
module interface. Load the plugin through OpenKore to check hook wiring.
Validate behavioral claims against an actual server and record the results.

## Commits

- Use a Conventional Commits subject under 73 characters.
- Explain the motivation in the body. Update the docs alongside behavior
  or design changes.
- Keep credentials, account names, and non-local server addresses out of
  commits.
