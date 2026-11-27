# Working on openkore-mvpTactician

Read this before changing code. It applies to people and to coding agents.

## Layout

```
mvpTactician.pl              Entry point loaded by OpenKore; wires the plugin
MvpTactician/Plugin.pm       Composition root: commands, hooks, lifecycle
MvpTactician/Model/          Pure domain code (no OpenKore globals)
t/                           Unit tests (Test::More)
docs/                        Architecture, mechanics, roadmap
```

The repository root is the plugin folder: it is cloned as
`openkore/plugins/mvpTactician`. OpenKore only auto-loads `*.pl` files up to
one folder deep, so modules live in `MvpTactician/*.pm` and tests use `.t`.

## Design rules

- **Dependency direction.** `Model` code never touches OpenKore globals
  (`$char`, `%config`, `$messageSender`, ...). OpenKore access goes through
  adapter classes, so the decision logic can be unit tested without a server.
- **One responsibility per package.** A tracker observes one thing; the
  planner only chooses; the executor only acts.
- **Open for new actions.** Each tactical action (Meteor Storm, heal, rebuff,
  Safety Wall placement, reposition) is its own class behind the same
  interface. Adding one must not require editing the planner.
- **Learn, don't assume.** Prefer timings measured from server packets over
  hard-coded formulas. When a constant is unavoidable, cite its source in
  `docs/mechanics.md`.
- **Fail safe.** When the plugin cannot estimate something, it must stop
  casting long skills, not guess.

## Code style

- Perl 5.12 compatible. Core modules and OpenKore's bundled modules only.
- `use strict; use warnings;` in every file. Tabs for indentation.
- Names say what things are (`SafetyWallTracker`, `safeWindowSeconds`).
- Comments explain why or a constraint, never what the code does.
- English everywhere: code, docs, commits, issues.

## Tests

- Every `Model` class has a test in `t/`. Cover failure paths and limits,
  not only the happy path.
- Run with OpenKore's Perl: `prove -I. t` or `perl t/<file>.t`.
- Plugin wiring is checked by loading it in OpenKore (`plugin load`,
  `plugin reload`, `plugin unload`) and reading the console.
- Behavior claims need a run against the local server, with the numbers.

## Commits

- Conventional Commits: `type(scope): imperative summary`, at most 72 chars.
- The body explains why. No tool or AI attribution.
- Update `docs/` in the same commit when behavior or design changes.

## Never

- Commit credentials, account names or server IPs other than localhost.
- Add a dependency that OpenKore does not already ship.
