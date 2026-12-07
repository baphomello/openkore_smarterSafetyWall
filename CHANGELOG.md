# Changelog

[Back to the README](README.md)

## Unreleased

- Use OpenKore's deferred-attack hook when available, retaining compatibility
  with older builds.
- Account for multiple observed attackers when estimating wall budgets and
  knockback direction, while preserving OpenKore's chosen attack target.
- Avoid visible Land Protector cells and unreachable replacement walls;
  recover after recent displacement even when the old wall has disappeared.
- Discard cancelled or rejected skill-lock samples and account for observed
  physical damage when estimating a `hold` wall's damage pool.
- Recover from displacement by returning to a wall, casting underfoot, or
  comparing their estimated times, configurable globally or per monster.
- Step onto a confirmed replacement sooner when an otherwise available
  guarded attack or self skill only fits on the replacement.
- Replan an acknowledged defensive step interrupted by the server, with
  bounded delays after repeated interruptions.
- Resume target selection when an attack approach is vetoed. Prepare a
  wall at a nearby eligible attack cell before stepping onto it.
- Discard incoming attack pressure and unfinished skill locks when the
  character changes maps. Completed timing samples remain available.
- Read ground occupancy and ownership together during planning and
  skill selection.

## 0.1.0-beta

- Choose `around`, `kite`, or `hold` per monster and configure its attack budget.
- Queue Safety Wall before automatic combat processing when a lock clears.
- Track Water Ball's volley using its own cast and damage packets.
- Continue combat while an unavailable or rejected wall waits for a retry.
- Preserve the active configuration and encounter when a settings reload fails.
- Query skill-specific coverage from eventMacro and opt out of the guard with `guard none`.
- Yield to OpenKore while standing on another caster's Safety Wall.
- Report repeated denials of guarded skills with the estimated lock and incoming attack rate.
- Refuse to load on OpenKore builds without movement tracking support.
