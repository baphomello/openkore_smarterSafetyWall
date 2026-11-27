# Architecture

Status: the Golden Thief Bug fight runs end to end. Trackers, the planner and
the action classes below are still the target design; today one tactic
decides from a plain snapshot.

## Decision loop (built)

```
 AI_pre (every 0.15 s) ──> Adapter::Kore->busy? ──yes──> wait
                                   │ no
                                   v
                 Adapter::Kore->snapshot ──> Tactic::SafetyWalls->decide ──> Adapter::Kore->execute
                                                                                   │
 hooks: monster_disappeared (boss died), packet_skillfail (Water Ball on a dry cell)
```

- The snapshot is a plain hash (cells, HP/SP, skills, my ground units), so
  the tactic and the geometry are tested without OpenKore.
- `busy` keeps requests from being sent while the server would drop them:
  during a cast, while a skill task waits for its confirmation, while the
  character walks, while Water Ball balls still fire, and during the
  caster's attack motion after a cast.

## Packages

| Package | Responsibility | Depends on OpenKore? |
|---|---|---|
| `MvpTactician::Plugin` | Composition root: commands, hooks, pacing, fight summary | Yes |
| `MvpTactician::Adapter::Kore` | Snapshot of the game, `busy` check, AI tasks for actions, dry-cell memory | Yes |
| `MvpTactician::Tactic::SafetyWalls` | One decision per tick for a melee boss fought from Safety Walls (`kite` or `around`) | No |
| `MvpTactician::Geometry` | Chebyshev distance, wall cells, nearest and best neighbor cells | No |
| `MvpTactician::Model::RunningAverage` | Bounded mean for the planned trackers | No |

Planned, not built: `Tracker::*` (cast profile, threat profile, wall
durability), `Model::FightState`, `Planner`, `Action::*`, `Executor`.

## Tactic::SafetyWalls

Priority, first match wins:

1. Not on a live wall (or on one over a cell without footing): step onto a
   spare wall, or wall a cell with footing, or walk to one, or wall under me.
2. Boss within 2 cells and no spare: pre-place the spare wall.
3. Boss within 2 cells and outside my Quagmire: Quagmire under me.
4. Eggs within Lord of Vermilion's splash of the boss: Lord of Vermilion on the boss.
5. Water Ball on the boss, only from a water cell.

| Pattern | Standing cells | Next wall |
|---|---|---|
| `kite` | Water cells touching the map's walls | Neighbor wall cell farthest from the boss |
| `around` | Any water cell | Neighbor cell next to the boss |

A wall counts as gone 4 s before its 50 s run out, which covers a Water Ball
volley (the caster cannot walk until it ends).

## OpenKore integration points

| Need | OpenKore source |
|---|---|
| My ground units (Safety Wall 0x7E, Quagmire 0x8E, Water Ball 0x86) | `%spells` (`type`, `sourceID`, `pos`) |
| Boss death vs out of sight | `monster_disappeared` hook, `$monster->{dead}` |
| Skill refused | `packet_skillfail` hook (`skillID`, `cause`) |
| Walk still running | `Utils::actorFinishedMovement` |
| Attack motion | `$char->{attack_delay}` (ms) and `$char->{last_skill_time}` |
| Queue a skill | `AI::ai_skillUse` (target ID, or x and y for ground skills) |
| Move one cell | `$char->move` |

## Why not change OpenKore's attack AI

The decision logic is specific to this playstyle and to Zero. Keeping it in a
plugin leaves OpenKore untouched and lets the plugin take over only while
fighting a configured MVP.
