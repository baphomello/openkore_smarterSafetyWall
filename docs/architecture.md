# Architecture

[Back to the README](../README.md) · [Mechanics](mechanics.md) ·
[Contributing](../CONTRIBUTING.md)

## Responsibilities

| Module | Responsibility |
| --- | --- |
| [smarterSafetyWall.pl](../smarterSafetyWall.pl) | Registers the plugin and starts it through OpenKore's normal loader. |
| [Plugin](../SafetyWall/Plugin.pm) | Registers hooks and runs the defensive cycle. |
| [Gate](../SafetyWall/Gate.pm) and [Rotation](../SafetyWall/Gate/Rotation.pm) | Gate target and skill selection, and track opportunities for an early wall change. |
| [Approach](../SafetyWall/Approach.pm) | Retains vetoed attack approaches until position or protection changes. It passes nearby attack cells to the defensive planner. |
| [Cycle](../SafetyWall/Cycle.pm) | Reuses matching threat snapshots, placement, and hold-strip calculations within the same cycle. |
| [Settings](../SafetyWall/Settings.pm) | Parses settings, validates profile values, and builds a planner per configuration. |
| [Kore](../SafetyWall/Kore.pm), [Actions](../SafetyWall/Kore/Actions.pm), [Threats](../SafetyWall/Kore/Threats.pm), and [Routes](../SafetyWall/Kore/Routes.pm) | Adapt actor and AI data, and queue wall casts and steps. |
| [Ground](../SafetyWall/Kore/Ground.pm) and [Water](../SafetyWall/Kore/Water.pm) | Read ground occupancy and ownership, track rejected cells, and keep temporary water-failure observations. |
| [SkillEvents](../SafetyWall/Kore/SkillEvents.pm) and [CastLock](../SafetyWall/Kore/CastLock.pm) | Read the character's casting and action animation from server packets. |
| [Events](../SafetyWall/Kore/Events.pm) | Adapt ground and movement notifications to encounter observations. |
| [AttackEligibility](../SafetyWall/Kore/AttackEligibility.pm) | Check attack candidates and adapt the no-method timeout on OpenKore versions without the deferred-skill hook. |
| [Encounter](../SafetyWall/Encounter.pm), [Events](../SafetyWall/Encounter/Events.pm), and [State](../SafetyWall/Encounter/State.pm) | Coordinate the encounter, record events, and build the current planning snapshot. |
| [HoldState](../SafetyWall/HoldState.pm) and [Retreat](../SafetyWall/Retreat.pm) | Retain the selected hold strip and recognize an OpenKore retreat. |
| [Ledger](../SafetyWall/Ledger.pm) and [Timing](../SafetyWall/Timing.pm) | Record wall ages and attacker types, recent attack pressure, and valid skill-lock samples. |
| [Transition](../SafetyWall/Transition.pm) | Wait for a requested wall or step to finish and give OpenKore time to act after a failed request. |
| [Planner](../SafetyWall/Planner.pm) | Returns the next action and answers whether a wall is ready or covers a skill lock. |
| [Placement](../SafetyWall/Planner/Placement.pm), [Hold](../SafetyWall/Planner/Hold.pm), and [Budget](../SafetyWall/Planner/Budget.pm) | Supply cell selection, strip rules, protection estimates, and replacement feasibility. |
| [Recovery](../SafetyWall/Planner/Recovery.pm) | Compare eligible walls and casting after displacement. |
| [Geometry](../SafetyWall/Geometry.pm) | Provides distances, wall shapes, and candidate search. |

## Decision loop

1. The encounter gathers the skill lock, confirmed walls, and threats,
   selects a profile, and maintains any hold strip. Hooks share matching
   decisions for the current cycle.
2. The planner works from plain state and returns a cast, move, or no action.
   The gate defers an attack or approach when protection is available or a
   defensive action is feasible. The adapter queues actions ahead of ordinary
   tasks when locks clear.
3. The transition waits for confirmation or movement, handles failure and
   interruption, and gives OpenKore time to act. The ledger records wall and
   timing observations for the next decision.

Within an AI cycle, cached decisions treat wall age as a snapshot. The next
cycle recomputes it; attack and wall observations invalidate the current
cycle immediately. The ground adapter reads occupancy and ownership in one
scan. The planner can be tested independently of packet decoding and skill
scheduling. See
[Mechanics](mechanics.md) for replacement thresholds, timing, and retries.

## OpenKore integration

The deferred-skill hook was merged in [OpenKore PR #4639](https://github.com/OpenKore/openkore/pull/4639).
The plugin uses its compatibility path on older supported versions.

| Hook or data | Purpose |
| --- | --- |
| `AI_start`, `route_before_move` | Plan before OpenKore processes automatic attacks and skills, and pause attack approaches while protection is feasible. |
| `mainLoop_post` | Release the decisions shared by hooks within one AI cycle. |
| `checkMonsterAutoAttack` | Delay the selection of a listed passive monster while the plugin can prepare the first wall. |
| `getBestTarget` | Temporarily exclude a target whose approach the plugin vetoed. OpenKore ranks the remaining targets. |
| `checkSelfCondition` | Check self skills and, without the deferred-skill hook, attack skills before selection. |
| `AI::Attack::shouldDeferSkill` | When available, defer an eligible attack skill while OpenKore preserves the target and considers alternatives. |
| `AI::Attack::main`, `AI_post`, `packet_pre/sendAttack` | Observe attack selection and consider an early wall change. |
| `packet_attack`, `packet/skill_use` | Record incoming attacks. Water Ball's own damage packets include the caster's action delay. |
| `packet/skill_cast`, `packet_skilluse`, `packet_castCancelled` | Track casts and discard the matching unfinished timing sample on cancellation. Periodic ground damage can arrive during another cast. |
| `packet/character_moves`, `packet/actor_movement_interrupted` | Recognize confirmed defensive steps and retreats, and handle interrupted movement. |
| `packet_areaSpell`, `packet/area_spell_multiple2`, `packet/area_spell_multiple3` | Observe own walls as ground packets arrive, including while AI is paused. |
| `packet_skillfail` | Discard the matching unfinished timing sample, end a rejected wall request, or record a Water Ball cause-zero failure. |
| `Network::Receive::map_changed` | Clear the map-specific encounter, including pending actions, incoming attack history, and unfinished locks. |
| `%spells` | Observe ground occupancy and wall ownership, positions, and levels. |
| `Plugins::register` reload callback | Keep the active encounter while the new settings are parsed and validated. |
| `SafetyWall::Plugin::covers($skill)` | Query current wall coverage for an eventMacro condition. The legacy `$wallCovers` scalar still reports the latest Lord of Vermilion estimate. |

The adapter reads `%spells` after the receiver registers ground units, so
placement and confirmation see the entire batch. An eventMacro queries
coverage at its trigger; `sl` schedules a separate task.
