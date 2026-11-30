# Development plan

[Back to the README](../README.md) · [Architecture](architecture.md)

## Completed in the current review

- The local lab harness puts its profile at
  `plugins/smarterSafetyWall/smarterSafetyWall.txt`. Installation checks
  cover the standard and cistern profiles and reject an incompatible
  plugin checkout before startup.
- When protection or a viable defensive action is unavailable, the
  OpenKore hooks permit normal combat and routing. Rejected and overdue
  wall requests have a bounded wait and a short retry delay.
- Skill coverage is checked during OpenKore slot selection. The plugin
  can delay attacks during its defensive step and lets OpenKore finish
  processing an already sent skill.
- Regression coverage exercises the plugin through its registered hooks,
  including on the lab's 32-bit Perl 5.12. A hidden OpenKore bot loaded
  and reloaded the cistern profile on the local server. In a separate
  practice encounter, a character with Safety Wall level 0 continued
  landing normal attacks on the boss after the plugin yielded control.
- Cast tracking now follows the server's start, completion and cancellation
  packets. It also accounts for the Renewal action animation after short
  casts. A cast interrupted by damage releases the pending wall immediately.
- An engaged listed monster in protection range has priority over an idle
  one. A `hold` strip retains its cells and anchor progress for two seconds
  across a gap in visibility, keyed to the same actor and map.
- In the paired lab encounters, the normal run's first wall was confirmed
  and the boss died before a replacement was due. Suppressing the first
  request in the second run released combat after 2.95 seconds. The first
  actual retry restored protection 8.66 seconds after the suppressed request.
  A separate probe verified the action animation on the server by submitting
  a wall once within that interval and once after it.
- A Hard lab encounter with 330 Flee and `hits 100` confirmed a full wall
  replacement. The replacement was visible 5.79 seconds before arrival.
  Water Ball began 0.06 seconds after arrival and its first hit landed
  1.37 seconds after arrival. The character defeated the boss.

## Next

1. Improve wall observation across packet formats and reloads. Correlate
   a confirmed wall with the requested level when its packet omits the
   level. Define which ledger observations survive a settings reload
   and bound attack history when no target is active.
2. Move user settings to the OpenKore control folder with an explicit
   migration path. Add validation messages for invalid configuration.
   Record the test command and the issue reproduction details in the
   contribution guide.

Measure lock release, wall request, wall confirmation, and arrival before
changing the decision interval or introducing a placement cache. Evaluate
the upstream `packet_areaSpell` notification separately with a real
multi-unit packet and a regression test.
