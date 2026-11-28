# Working on openkore-safetyWall

Read this before changing code. It applies to people and to coding agents.

## Layout

```
safetyWall.pl            Entry point loaded by OpenKore
safetyWall.txt           Settings (OpenKore config syntax)
SafetyWall/Plugin.pm     Composition root: settings, hooks, loop
SafetyWall/Kore.pm       The only package that reads OpenKore or queues tasks
SafetyWall/Planner.pm    Pure: next wall or step
SafetyWall/Ledger.pm     Pure: wall ages and attacks taken
SafetyWall/Geometry.pm   Pure: cell arithmetic
t/                       Unit tests (Test::More)
docs/                    Architecture, mechanics, roadmap
```

The repository root is the plugin folder: it is cloned as
`openkore/plugins/safetyWall`. OpenKore auto-loads `*.pl` files up to one
folder deep.

## Design rules

- **Only what OpenKore lacks.** Attacking, chasing, healing and buffs stay
  with OpenKore's own settings; instance mechanics fit eventMacro. The plugin
  keeps the character on Safety Walls and nothing else.
- **Dependency direction.** Pure packages never touch OpenKore globals
  (`$char`, `%config`, ...). OpenKore access goes through `SafetyWall::Kore`,
  so the decisions can be unit tested without a server.
- **Do not starve OpenKore, do not wait on it.** Wait only for the server's
  lock (cast, volley, attack motion, walk); queue on top of OpenKore's tasks.
- **Cite constants.** Every game number has its source in `docs/mechanics.md`.

## Code style

- Perl 5.12 compatible. Core modules and OpenKore's bundled modules only.
- `use strict; use warnings;` in every file. Tabs for indentation.
- Names say what things are. Comments explain why or a constraint, never what
  the code does.
- English everywhere: code, docs, commits, issues.

## Tests

- Every pure package has a test in `t/`. Cover failure paths and limits.
- Run with OpenKore's Perl: `prove -I. t` or `perl t/<file>.t`.
- Plugin wiring is checked by loading it in OpenKore and reading the console.
- Behaviour claims need a run against a server, with the numbers.

## Commits

- Conventional Commits: `type(scope): imperative summary`, at most 72 chars.
- The body explains why. No tool or AI attribution.
- Update `docs/` in the same commit when behaviour or design changes.

## Never

- Commit credentials, account names or server IPs other than localhost.
- Add a dependency that OpenKore does not already ship.
