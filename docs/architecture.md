# Architecture

## Loop

```
 AI_pre (every 0.15 s)
   Ledger->sync(my walls)                 # first-seen time per wall
   listed monster and its configured pattern within reach? ── no ──> nothing (OpenKore acts)
   Kore->busy? (cast, volley, walk, attack motion, own wall pending) ── yes ──> wait
   Planner->decide(state) ──> wall on a cell | step onto a wall | nothing
   Kore queues it above OpenKore's own tasks

 every cycle: OpenKore route with attackID/runFromTarget, on my wall, listed monster within reach ──> dropped
 checkMonsterAutoAttack (listed monster within reach, no wall under me, wall castable) ──> OpenKore skips it as a target
 checkSelfCondition (attack/combo/self-skill block of a guarded skill, listed monster in sight, wall would not outlast a lock) ──> OpenKore skips the block
 $SafetyWall::Plugin::wallCovers ──> the same answer for eventMacro (Eval condition)
 each cycle: a guarded skill being cast or its volley firing ──> lock length and attacks received are recorded

 packet_attack, packet/skill_use (target = me) ──> Ledger->attacked(my cell, damage)
 packet_skillfail (Water Ball, cause 0) ──> Kore remembers the cell as dry
```

OpenKore keeps attacking, chasing and healing. A wall or a step queued on top
of its tasks runs first; OpenKore's own skill resumes after it. OpenKore does
not pick a listed monster as a target while the character has no wall under
it, unless no wall can be cast (no SP or gems), so it is never stalled. A
monster that is already attacking the character is fought regardless: by then
it is within `distance` and the wall is going up.

## Packages

| Package | Responsibility | Reads OpenKore? |
|---|---|---|
| `safetyWall.pl` | Entry point: builds and registers the plugin | Yes |
| `SafetyWall::Plugin` | Reads `safetyWall.txt`, registers hooks, runs the loop | Yes |
| `SafetyWall::Kore` | OpenKore reads and actions: walls, monsters, footing, `busy`, cast and move | Yes |
| `SafetyWall::Ledger` | Age of each wall and the attacks it took | No |
| `SafetyWall::Planner` | Next wall or step for a pattern | No |
| `SafetyWall::Geometry` | Chebyshev distance, wall cells, nearest and best neighbor cells | No |

## Locks

A guarded skill (Water Ball by default) locks the character: during its cast
and its volley it can neither cast nor walk, so the plugin cannot move it to
a new wall. The plugin keeps the longest of the last eight measured locks
per skill and estimates the incoming attacks from their recent rate. The
planner checks the time and attacks left for the step and for any guarded
cast. `Planner::covers` answers the
same question for the wall under the character, and OpenKore's slot for the
guarded skill is skipped while it says no.

## Planner rules

1. No listed monster within `distance`: nothing.
2. On a current wall, the next wall may be cast once there is no usable
   replacement and half of its duration or hit budget has elapsed.
3. On a spent wall or one without footing, step onto a usable replacement
   when one is already up.
4. No wall under me: return to a usable wall, cast one here, or first walk
   to a cell with footing.

`busy` waits only for the server's lock: during a cast, while Water Ball balls
fire, while walking, and while my own wall request is pending. Water Ball
hits extend the wait to cast a new wall by the server's attack motion even
after the last ground unit disappears. An ongoing Storm Gust field does
not prevent a wall cast.

The plugin resolves a monster's pattern and hit budget together. The global
pattern supplies the default for existing monster blocks. An around profile
with preferWater enabled scores the surrounding water when choosing a wall
cell. A hold strip belongs to one actor on the current map. Once engaged,
the plugin keeps that actor selected while it is visible. The planner
prepares or uses replacement cells inside that strip and rechecks the
knockback direction before using a cell. It picks the
nearest eligible strip unless the monster profile specifies an anchor.
In-place renewal still checks the profile's `wallDistance` when configured.
A map change clears the strip.

## OpenKore integration points

| Need | OpenKore source |
|---|---|
| My ground units (Safety Wall 0x7E, Water Ball 0x86) and their level | `%spells` (`type`, `sourceID`, `pos`, `lvl`) |
| Attacks on me | `packet_attack` (`targetID`, `dmg`), `packet/skill_use` (`targetID`, `damage`) |
| Hold OpenKore's first attack | `checkMonsterAutoAttack` (`monster`, `return`) |
| Water Ball refused | `packet_skillfail` (`skillID`, `cause`) |
| Walk still running | `Utils::actorFinishedMovement` |
| Water Ball action lock | `packet/skill_use` (`skillID`, `sourceID`, `src_speed` in ms) |
| Settings | `FileParsers::parseConfigFile` on `safetyWall.txt` |
| Queue a ground skill or a step | `AI::ai_skillUse` (x, y), `$char->move` |
