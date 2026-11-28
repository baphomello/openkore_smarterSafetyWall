# Architecture

## Loop

```
 AI_pre (every 0.15 s)
   Ledger->sync(my walls)                 # first-seen time per wall
   nearest listed monster within reach? ── no ──> nothing (OpenKore acts)
   Kore->busy? (cast, volley, walk, attack motion, own wall pending) ── yes ──> wait
   Planner->decide(state) ──> wall on a cell | step onto a wall | nothing
   Kore queues it above OpenKore's own tasks

 packet_attack, packet/skill_use (target = me) ──> Ledger->attacked(my cell, damage)
 packet_skillfail (Water Ball, cause 0) ──> Kore remembers the cell as dry
```

OpenKore keeps attacking, chasing and healing. A wall or a step queued on top
of its tasks runs first; OpenKore's own skill resumes after it.

## Packages

| Package | Responsibility | Reads OpenKore? |
|---|---|---|
| `safetyWall.pl` | Entry point: builds and registers the plugin | Yes |
| `SafetyWall::Plugin` | Reads `safetyWall.txt`, registers hooks, runs the loop | Yes |
| `SafetyWall::Kore` | OpenKore reads and actions: walls, monsters, footing, `busy`, cast and move | Yes |
| `SafetyWall::Ledger` | Age of each wall and the attacks it took | No |
| `SafetyWall::Planner` | Next wall or step for a pattern | No |
| `SafetyWall::Geometry` | Chebyshev distance, wall cells, nearest and best neighbor cells | No |

## Planner rules

1. No listed monster within `distance`: nothing.
2. On a current wall that is not spent and has footing: nothing.
3. A new wall next to me (not spent, not under the monster, with footing): step onto it.
4. On a spent wall (or one without footing): cast a new wall on the pattern's next cell.
5. No wall under me: a wall here, or first a walk to the nearest cell with footing.

`busy` waits only for the server's lock: during a cast, while Water Ball balls
fire, during the attack motion after a cast, while walking, and while my own
wall request is pending. Waiting for OpenKore's queue instead left no room: its
attack requests the next skill as soon as the last one ends.

## OpenKore integration points

| Need | OpenKore source |
|---|---|
| My ground units (Safety Wall 0x7E, Water Ball 0x86) and their level | `%spells` (`type`, `sourceID`, `pos`, `lvl`) |
| Attacks on me | `packet_attack` (`targetID`, `dmg`), `packet/skill_use` (`targetID`, `damage`) |
| Water Ball refused | `packet_skillfail` (`skillID`, `cause`) |
| Walk still running | `Utils::actorFinishedMovement` |
| Attack motion | `$char->{attack_delay}` (ms), `$char->{last_skill_time}` |
| Settings | `FileParsers::parseConfigFile` on `safetyWall.txt` |
| Queue a ground skill or a step | `AI::ai_skillUse` (x, y), `$char->move` |
