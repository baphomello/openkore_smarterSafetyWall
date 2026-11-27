# Architecture

Status: design. Only `Plugin` and `Model::RunningAverage` exist today; the
rest is the agreed target. Update this page when that changes.

## Decision loop

```
 server packets ──> Trackers ──> Fight state ──> Planner ──> Executor ──> OpenKore AI
                        ^                                         │
                        └──────────── outcome of the action ──────┘
```

1. **Trackers** turn packets into facts: where my Safety Walls are, how long
   my casts took, how the MVP swings and hits.
2. **Fight state** is an immutable snapshot of those facts for one AI tick.
3. **Planner** estimates the safe window and ranks the actions that fit.
4. **Executor** queues the chosen action as normal OpenKore tasks.
5. The result (cast finished, interrupted, wall broken) feeds the trackers.

## Packages

| Package | Responsibility | Depends on OpenKore? |
|---|---|---|
| `MvpTactician::Plugin` | Composition root: builds objects, registers hooks and commands, unloads cleanly | Yes |
| `MvpTactician::Adapter::*` | Read OpenKore state and send requests (spells, statuses, skills, AI queue) | Yes |
| `MvpTactician::Tracker::SafetyWall` | Walls under the character, blocked hits, expiry | No |
| `MvpTactician::Tracker::CastProfile` | Observed cast duration per skill and level | No |
| `MvpTactician::Tracker::ThreatProfile` | Swing interval, hit rate and damage per MVP | No |
| `MvpTactician::Model::RunningAverage` | Bounded mean used by the trackers | No |
| `MvpTactician::Model::FightState` | Snapshot handed to the planner | No |
| `MvpTactician::Planner` | Safe window estimate and action choice | No |
| `MvpTactician::Action::*` | One class per tactical option, same interface | No |
| `MvpTactician::Executor` | Runs the chosen action through adapters | Through adapters |

## Action interface

Every action answers the same questions, so the planner never needs to know
which actions exist:

| Method | Answer |
|---|---|
| `isAvailable($state)` | Can it run now (skill learned, SP, item, cooldown)? |
| `durationSeconds($state)` | How long the character is exposed while doing it |
| `value($state)` | How much it helps right now (damage, safety, recovery) |
| `execute($executor, $state)` | Queue it |

## OpenKore integration points

| Need | OpenKore source |
|---|---|
| Ground units (Safety Wall) | `%spells` / `@spellsID`, `whenGroundStatus` in `src/Misc.pm` |
| My cast start and duration | `packet/skill_cast` |
| Hits on me (damage, miss, block) | `packet/actor_action` and skill damage packets |
| Statuses (Energy Coat, post delay) | `$char->{statuses}` |
| Queue a skill | `main::ai_skillUse2` |
| Move one cell | `$char->move` / `main::ai_route` |

## Why not change OpenKore's attack AI

The decision logic is specific to this playstyle and to Zero. Keeping it in a
plugin leaves OpenKore untouched and lets the plugin take over only while
fighting a configured MVP.
