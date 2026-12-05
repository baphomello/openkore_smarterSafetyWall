# Architecture

[Back to the README](../README.md) · [Mechanics](mechanics.md) ·
[Contributing](../CONTRIBUTING.md)

## Responsibilities

| Module | Responsibility |
| --- | --- |
| [smarterSafetyWall.pl](../smarterSafetyWall.pl) | Registers the plugin and starts it through OpenKore's normal loader. |
| [Plugin](../SafetyWall/Plugin.pm) | Registers hooks and runs the defensive cycle. |
| [Gate](../SafetyWall/Gate.pm) | Decides when OpenKore may select a target or skill, or continue an attack route. |
| [Approach](../SafetyWall/Approach.pm) | Retains vetoed attack approaches until position or protection changes. It passes nearby attack cells to the defensive planner. |
| [Cycle](../SafetyWall/Cycle.pm) | Reuses matching placement and hold-strip calculations within the same cycle. |
| [Settings](../SafetyWall/Settings.pm) | Parses settings, validates profile values, and builds a planner per configuration. |
| [Kore](../SafetyWall/Kore.pm), [Threats](../SafetyWall/Kore/Threats.pm), and [Routes](../SafetyWall/Kore/Routes.pm) | Adapt OpenKore actor, map, packet, route, and AI data and queue wall casts and steps. |
| [Ground](../SafetyWall/Kore/Ground.pm) | Reads occupied cells and wall ownership from ground units and tracks rejected and dry cells. |
| [SkillEvents](../SafetyWall/Kore/SkillEvents.pm) and [CastLock](../SafetyWall/Kore/CastLock.pm) | Read the character's casting and action animation from server packets. |
| [Encounter](../SafetyWall/Encounter.pm) | Builds the current planning state. |
| [HoldState](../SafetyWall/HoldState.pm) | Retains the selected strip for the same actor and map across gaps in visibility. |
| [Ledger](../SafetyWall/Ledger.pm) and [Timing](../SafetyWall/Timing.pm) | Record wall ages, attacks received, attack rate, and skill lock samples. |
| [Transition](../SafetyWall/Transition.pm) | Wait for a requested wall or step to finish and give OpenKore time to act after a failed request. |
| [Planner](../SafetyWall/Planner.pm) | Returns the next action and answers whether a wall is ready or covers a skill lock. |
| [Placement](../SafetyWall/Planner/Placement.pm), [Hold](../SafetyWall/Planner/Hold.pm), and [Budget](../SafetyWall/Planner/Budget.pm) | Supply cell selection, strip rules, and protection estimates to the planner. |
| [Geometry](../SafetyWall/Geometry.pm) | Provides distances, wall shapes, and candidate search. |

## Decision loop

1. During an engagement, the plugin may stop an attack route while it has
   usable protection or an achievable defensive action. When protection is
   unavailable, OpenKore can continue with that route and choose its skills.
2. The encounter samples the current skill lock and synchronizes its ledger
   with the character's confirmed Safety Wall units. It prioritizes an
   engaged monster the plugin can protect against, then applies hold
   continuity and distance to select the profile.
3. For `hold`, the encounter selects a strip where needed. A retained strip
   stays associated with that actor on that map for two seconds after the
   last observation. Character death or a map change clears it immediately.
4. Once the character is free, the planner returns a cast, a move, or no
   action. The adapter queues that action above OpenKore's ordinary tasks.
5. The encounter waits for a server-confirmed wall or for the defensive
   step to finish. A rejected or overdue request opens a short retry
   window in which OpenKore is free to act without that protection.
   A server-confirmed interrupted step is replanned after any skill lock;
   repeated interruptions use a separate bounded delay.

The planner works from coordinates, wall observations, attack estimates,
and map predicates. It can be tested independently of packet decoding and
skill scheduling. The ground adapter reads occupancy and ownership in the
same scan so each decision uses a consistent view of the standing cell.

## OpenKore integration

| Hook or data | Purpose |
| --- | --- |
| `AI_start`, `route_before_move` | Plan before OpenKore processes automatic attacks and skills, and pause attack approaches while protection is feasible. |
| `mainLoop_post` | Release the decisions shared by hooks within one AI cycle. |
| `checkMonsterAutoAttack` | Delay the selection of a listed passive monster while the plugin can prepare the first wall. |
| `getBestTarget` | Temporarily exclude a target whose approach the plugin vetoed. OpenKore ranks the remaining targets. |
| `checkSelfCondition` | Check defensive steps, wall position, and coverage before OpenKore selects an attack or guarded skill slot. |
| `packet_attack`, `packet/skill_use` | Record incoming attacks. Water Ball's own damage packets include the caster's action delay. |
| `packet/skill_cast`, `packet_skilluse`, `packet_castCancelled` | Track the announced cast, matching completion and cancellation. Periodic ground damage can arrive during another cast. |
| `packet/character_moves`, `packet/actor_movement_interrupted` | Recognize a requested step acknowledged by the server and release it if the character stops before the destination. |
| `packet_skillfail` | End a rejected wall request or record a Water Ball cause-zero failure against the current standing cell. |
| `Network::Receive::map_changed` | Clear the map-specific encounter, including pending actions, incoming attack history, and unfinished locks. |
| `%spells` | Observe ground occupancy and wall ownership, positions, and levels. |
| `Plugins::register` reload callback | Keep the active encounter while the new settings are parsed and validated. |
| `SafetyWall::Plugin::covers($skill)` | Query current wall coverage for an eventMacro condition. The legacy `$wallCovers` scalar still reports the latest Lord of Vermilion estimate. |

OpenKore retains its combat configuration. The adapter waits for the
server's cast, volley, and movement state and lets OpenKore finish
processing a skill that has already been sent. The slot checks run during
skill selection. An eventMacro queries coverage at its trigger and `sl`
schedules a separate task. The adapter reads `%spells` after the receiver
registers ground units, so placement and wall confirmation see the entire batch.
