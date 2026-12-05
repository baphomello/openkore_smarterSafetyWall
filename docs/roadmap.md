# Development plan

[Back to the README](../README.md) · [Architecture](architecture.md)

## Validation history

- The local lab harness puts its profile at `control/smarterSafetyWall.txt`.
  Installation checks cover the standard and cistern profiles and reject an incompatible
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
- A wall confirmed without a level inherits the matching pending request's
  level. A settings reload preserves visible walls and their observed age
  and attacks. The five-second attack history is pruned on receipt, and
  explicit Lucky Dodges contribute to the rate without wearing down a wall.
  A local OpenKore run confirmed that a live level 7 wall retained its
  inferred level, age and attack count through a settings reload after an
  omitted level and controlled attack events were simulated.
- Placement avoids occupied Safety Wall and Pneuma cells and temporarily
  excludes cells rejected by the server. Water-aware placement can prepare
  an early replacement on a wet cell after a dry-cell failure. The lab
  confirmed both footprints using units cast by another character.
- Settings live in the active OpenKore control folder. The plugin reports
  invalid settings and directs existing users to the migration path. The
  contribution guide lists the test command and reproduction details.
- A full Hard Cisterna run from the control folder cleared the boss with
  330 Flee and `hits 100`. The Wizard completed a wall swap and began the
  next Storm Gust 0.03 seconds after arrival.
- A live, isolated rAthena fixture sent a 42-byte `09CA` containing two
  Storm Gust ground units. The test emitter deliberately grouped the units.
  OpenKore registered both and called `packet_areaSpell` only for the last.
  Replaying the captured bytes confirmed the failure on the current
  receiver and passed with a local candidate that notifies once per unit
  in packet order after registering the full batch.
- A full Hard Cisterna run with 330 Flee and `hits 100` cleared the boss
  and measured one wall replacement. The wall request entered the queue
  364 ms after Water Ball released the lock. It reached the wire 30 ms
  later and was confirmed after another 239 ms. The planner waited
  10.045 s for the movement window, then took 219 ms from queuing the step
  to arrival. The next Storm Gust lock began 95 ms after arrival.
- The plugin now plans in `AI_start`, responds when a lock clears and
  reuses matching decisions across hooks in the same cycle. In a dry-map
  fixture with the same four hook calls, searches dropped from four to
  one per cycle. The plugin tracks Water Ball through its cast and hits.
- A full Hard Cisterna run in XKore 1 at 330 Flee and `hits 100` cleared the
  boss. One replacement was sent 0.6 ms after it entered the queue and
  was confirmed after 282 ms. The step took 170 ms and Water Ball began
  94 ms after arrival. The replacement was confirmed 16.4 s before the
  step was queued. The trace recorded at most one placement decision
  per active decision cycle in that run.
- OpenKore merged the batched notification fix as `48148f476`.
  [OpenKore PR #4595](https://github.com/OpenKore/openkore/pull/4595).

- A full XKore 1 run against Ancient Golden Thief Bug 3975 used 1,200,000
  HP, Fire 2, and the 330 Flee Wizard. The boss died 295 seconds after
  the first wall request. Ten complete swaps gave median times of 293 ms
  from send to confirmation, 197 ms from step to arrival, and 64 ms
  from arrival to the next offensive cast. A settings reload with an
  invalid key preserved the same active encounter and standing wall.
- A separate visible practice run used a fixed hold anchor and Storm Gust
  with Water Ball disabled. Suppressing the first wall let OpenKore begin
  its next offensive cast after 2.60 s and restored protection after 6.79 s.
  The server confirmed 300 seconds of Mystical Amplification after the
  lab simulated loss of the client's active status inside the arena.

- A two-character lab run verified that the solo plugin yielded while the
  Wizard stood on another caster's Safety Wall. After the server removed
  that wall, the plugin cast and confirmed the Wizard's own wall on the
  same cell. Hook tests cover this behavior in all three patterns.
- In a local OpenKore run, a confirmed Safety Wall and a Chonchon's attacks
  let us test guard reporting with a controlled 10 s action lock. The
  warning appeared 5.12 s after the first denial at 1.00 attack/s. The same
  slot passed when its test lock was reduced to 0.25 s.
- OpenKore `69eed58e2` reported the plugin's missing movement API and
  still logged in to the local server. At the minimum revision `1c49aede4`,
  the beta loaded the example profile with a local monster ID and the
  server confirmed its Safety Wall.
- In the Hard Cisterna on OpenKore `efbab6e52` and XKore 1, a Thief Bug Egg
  started ten cells away from a Wizard on Safety Wall. With a nine-cell
  attack range, OpenKore resumed Water Ball on the boss 0.73 s after
  requesting the blocked approach. The server confirmed the replacement
  at the meeting cell before the character stepped onto it. OpenKore
  then selected the egg and killed it with Napalm Vulcan 5 from that wall.
- A fixture with 76 ground units and three skill checks went from 13
  ground-list scans to five per AI cycle, with the same slot decisions.
  A headless local run confirmed a Safety Wall, reloaded the active
  settings, and returned from the arena.
- During a Maya lab run with plugin `2171b9f`, OpenKore `efbab6e52`, XKore 1,
  380 Flee and `hits 11`, the server confirmed a replacement wall. A Heal
  request followed the step request by 90 ms,
  and the server reported movement interrupted at the original cell 20 ms
  later. The plugin requested the step again 6.62 s after the first request.
  While waiting, OpenKore found no usable attack slot, dropped the target,
  and attempted to teleport. A later `hits 20` profile made six successful
  swaps in the same fight. These observations do not establish that every
  interrupted step follows the same timing or that Heal caused the stop.
- A controlled local server probe reproduced the sequence by sending Heal
  immediately after the movement acknowledgement. The previous version
  requested another step after 6.54 s and arrived protected after 6.77 s;
  the candidate requested it after 0.62 s and arrived after 0.96 s. In a
  separate automatic-attack run, Cold Bolt was requested 0.06 s after protected
  arrival and dealt damage 0.63 s later. The probe
  selected the target, injected attack observations to age the wall, and held
  the attack slot until Heal was requested. The server supplied the wall,
  movement, healing and damage events; arrival used OpenKore's finished
  movement estimate.
  In that automatic run, relative to the replacement-wall request, the
  server confirmed the wall at 0.25 s, the step was requested at 0.56 s,
  interrupted at 0.59 s, and retried at 1.18 s. Protected arrival was at
  1.42 s, the attack request at 1.48 s and the damage at 2.05 s.

## Next

- Check whether OpenKore needs a way to distinguish a temporarily vetoed
  attack slot from a missing attack method before dropping the target.
- Compare wall request, confirmation, and arrival times across maps and
  profiles. Include how long a prepared wall stands unused.
- Add a native batched `09CA` capture when one is available to extend the
  coverage of the existing controlled replay.
