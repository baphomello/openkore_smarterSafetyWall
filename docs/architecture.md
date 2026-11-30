# Architecture

[Back to the README](../README.md) · [Mechanics](mechanics.md) ·
[Contributing](../AGENTS.md)

## Responsibilities

| Module | Responsibility |
| --- | --- |
| [smarterSafetyWall.pl](../smarterSafetyWall.pl) | Registers the plugin and starts it through OpenKore's normal loader. |
| [Plugin](../SafetyWall/Plugin.pm) | Registers hooks, runs the loop, and applies OpenKore's route and skill checks. |
| [Settings](../SafetyWall/Settings.pm) | Parses settings, validates profile values, and builds a planner per configuration. |
| [Kore](../SafetyWall/Kore.pm) and [Threats](../SafetyWall/Kore/Threats.pm) | Adapt OpenKore actor, map, packet, and AI data and queue wall casts and steps. |
| [Encounter](../SafetyWall/Encounter.pm) | Builds the current planning state and keeps the selected hold strip attached to its target and map. |
| [Ledger](../SafetyWall/Ledger.pm) and [Timing](../SafetyWall/Timing.pm) | Record wall ages, attacks received, attack rate, and skill lock samples. |
| [Planner](../SafetyWall/Planner.pm) | Returns the next action and answers whether a wall is ready or covers a skill lock. |
| [Placement](../SafetyWall/Planner/Placement.pm), [Hold](../SafetyWall/Planner/Hold.pm), and [Budget](../SafetyWall/Planner/Budget.pm) | Supply cell selection, strip rules, and protection estimates to the planner. |
| [Geometry](../SafetyWall/Geometry.pm) | Provides distances, wall shapes, and candidate search. |

## Decision loop

1. `AI_pre` checks pending OpenKore tasks. During an engagement, the plugin
   can prevent an attack approach from walking off a wall or remove a
   pending cast that would exceed its protection.
2. The encounter samples the current skill lock and synchronizes its ledger
   with the character's confirmed Safety Wall units. It selects the listed
   monster and builds the state for its profile.
3. For `hold`, the encounter selects a strip where needed. A retained strip
   stays associated with that actor on that map. A map change clears it.
4. Once the character is free, the planner returns a cast, a move, or no
   action. The adapter queues that action above OpenKore's ordinary tasks.

The planner works from coordinates, wall observations, attack estimates,
and map predicates. It can be tested independently of packet decoding and
skill scheduling.

## OpenKore integration

| Hook or data | Purpose |
| --- | --- |
| `AI_pre`, `route_before_move` | Plan walls and check combat approaches and pending casts. |
| `checkMonsterAutoAttack` | Allow a listed target to be picked when a wall is ready, or when a new one cannot be cast. |
| `checkSelfCondition` | Check the character's position and wall coverage for OpenKore skill slots. |
| `packet_attack`, `packet/skill_use` | Record incoming attacks. Water Ball's own damage packets include the caster's action delay. |
| `packet_skillfail` | Record a Water Ball cause-zero failure against the current standing cell. |
| `Network::Receive::map_changed` | Clear the selected hold strip. |
| `%spells` | Read the character's wall and Water Ball units, including their positions and levels. |
| `$SafetyWall::Plugin::wallCovers` | Publish the estimated Lord of Vermilion coverage for an eventMacro condition. |

OpenKore retains its combat configuration. The adapter waits for the
server's cast, volley, and movement state and for its own pending wall
request. Normal combat tasks remain in OpenKore's queue.
