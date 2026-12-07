# Validation

[Back to the README](../README.md) · [Development plan](roadmap.md) ·
[Mechanics](mechanics.md)

The automated suite covers the planner and registered OpenKore hooks,
including 32-bit Perl 5.12. The measurements below are observations from
an isolated rAthena lab, not guarantees for other servers or encounters.
For the test command and reproduction details, see [Contributing](../CONTRIBUTING.md).

## Server and integration checks

The working tree based on plugin `7087a18` was checked against OpenKore
`efbab6e523`, rAthena lab `c8a929d5e0`, and 32-bit Perl 5.12 in hidden
XKore 0 sessions:

- After the review fixes, a passive egg's engagement was simulated while the
  real OpenKore AI and server handled combat. With a deliberately long guarded
  lock, the target remained selected beyond the six-second no-method timeout,
  including after the test artificially expired that timeout. After reducing
  the configured lock and reloading, Cold Bolt dealt 312 damage.
- A test hook switched AI off after the server announced a Safety Wall cast.
  Seven seconds after confirmation, the plugin reported age 7.08 s, level 10,
  and a 0.25 s placement. After resuming, a real Cold Bolt cast plus post-delay
  lasted 0.86 s in the log; the plugin measured 0.89 s.
- A separate `runFromTarget` run confirmed movement from (139, 93) to
  (136, 93), followed by a new wall at the destination. The server confirmed
  it 0.25 s after the request; damage was not measured in that run.
- With an actual Mandragora attacking and `manualAI 2` on Cold Bolt, manual
  AI dealt 359 damage without a plugin wall request. After switching to
  automatic AI, the plugin requested a wall and the server confirmed it
  0.27 s later.
- A GM used Wide Stun in an isolated PvP instance. A monster appeared while
  the server-reported stun was active; no wall was requested during the
  4.23-second status. The first request came 0.30 s after it ended and was
  interrupted; the next request was made 3.13 s later and confirmed after
  0.26 s. In a separate run, an existing wall was one cell away: no step was
  requested during stun, and the character reached it after the status ended.
- With `runFromTarget` enabled, OpenKore's real retreat route was not vetoed.
  It moved two cells away from the initial confirmed wall; the plugin
  requested protection at the new cell 0.31 s after the movement packet. The
  server confirmed that wall 0.25 s later. Damage was not measured in this
  retreat run.
- An interrupted-step fixture injected three attack observations, withheld
  attack selection until the first movement acknowledgement, and prevented
  the resulting artificial target timeout. The server confirmed the new
  wall 0.26 s after the successful request. Heal interrupted the step;
  retry took 0.61 s, protected arrival 1.05 s, and the attack request came
  0.09 s after arrival. The server then reported 326 Cold Bolt damage.

- The lab loaded and reloaded its control-folder profile; installation checks
  covered its standard and Cisterna profiles and rejected incompatible plugin
  checkouts. A character without Safety Wall continued attacking when the
  plugin yielded. A failed settings reload retained the active encounter and
  wall. A level 7 wall retained its inferred level, age, and attack count
  across a successful reload with a simulated missing level.
- On OpenKore `69eed58e2`, the plugin reported the missing movement API while
  the client still logged in. On the minimum supported revision `1c49aede4`,
  it loaded a local profile and the server confirmed a wall.
- A two-character run verified yielding on another caster's Safety Wall and
  casting an owned wall after it disappeared. Other-character casts also
  verified Safety Wall and Pneuma occupancy. Hook tests cover all patterns.
- A guard fixture logged a 10-second action lock after 5.12 seconds of denial
  at 1 attack/s; the same slot passed with a 0.25-second lock. A fixed-anchor
  hold run used Storm Gust, and the lab confirmed 300 seconds of Mystical
  Amplification after simulating a lost client status.
- A grouped 42-byte `09CA` fixture with two Storm Gust units registered both,
  but the original receiver notified only the last. A replay passed with the
  fix merged in [OpenKore PR #4595](https://github.com/OpenKore/openkore/pull/4595)
  (`48148f476`). The fixture deliberately grouped units; a native batched
  server capture remains on the [plan](roadmap.md#next).
- In a dry-map fixture, four equivalent hook checks shared one placement
  decision instead of four per cycle. Another fixture with 76 ground units
  and three skill checks reduced ground-list scans from 13 to five without
  changing the slot decisions.

With the plugin working tree based on `a487b16`, a separate passive-egg
probe simulated engagement and held Cold Bolt behind a 46-second guard. On
OpenKore `23e8549ea`, a temporary plugin copy without its legacy timeout
workaround lost the target after six seconds. With the deferred-skill hook
later merged in OpenKore PR #4639, the target remained selected; lowering the
guard allowed Cold Bolt to deal 300 damage. On OpenKore `efbab6e523`, the
plugin's compatibility path also retained the target and resumed for 299
damage. Both used XKore 0; the same comparison in XKore 1 used a passive
Red Plant and simulated engagement.
The baseline lost its target, while the hook retained it beyond the
no-method timeout. After lowering the guard, the server confirmed 1 Cold Bolt
damage; the plant takes one damage per hit.

## Wall timing

Times are measured within each run; different rows describe different
encounters and are not direct benchmarks against each other.

An instrumented XKore 0 probe with the hook in a working tree based
on OpenKore `23e8549ea` measured an interrupted step in a controlled encounter.
It injected three attack observations and temporarily held attack selection.
The replacement was requested 0.08 s after the observations and confirmed
0.25 s later. After Heal interrupted the step, the retry was requested 0.03 s
after Action Delay ended; protected arrival followed 0.17 s later, and Cold
Bolt was requested in the same 0.01 s log interval. The server reported 408
damage. In a separate run with the target explicitly selected, the next
attack was requested 0.10 s after protected arrival. All six cycle lookups
missed the cache; the planner spent 0.90 ms in total, and 23 ground inspections
took 0.41 ms. These figures describe controlled runs and do not establish a
general performance limit or benefit from a larger cache.

Another automatic-target probe placed the lab GM beside the monster. OpenKore
excluded that target under its player-distance rule; after the GM was added to
the test profile's `tankersList`, automatic selection and damage resumed.

| Scenario | Observations |
| --- | --- |
| Suppressed first request | OpenKore resumed after 2.95 s; the first retry restored protection at 8.66 s. In a separate hold run, those times were 2.60 s and 6.79 s. A separate server probe checked a wall request during and after the action animation. |
| Hard Cisterna, 330 Flee, `hits 100` | A confirmed replacement stood 5.79 s before arrival. Water Ball started 0.06 s after arrival and first hit at 1.37 s. Another cleared run started Storm Gust 0.03 s after arrival. |
| Hard Cisterna, 330 Flee, `hits 100` | One trace recorded 364 ms from Water Ball lock release to request, 30 ms to send, 239 ms to confirmation, 10.045 s waiting for the movement window, 219 ms from step to arrival, and 95 ms to the next Storm Gust lock. |
| Hard Cisterna, XKore 1, 330 Flee, `hits 100` | A request was sent 0.6 ms after queuing and confirmed 282 ms later. The step took 170 ms, Water Ball started 94 ms after arrival, and the wall had been confirmed 16.4 s before the step. The run recorded at most one placement decision per active cycle. |
| Ancient Golden Thief Bug 3975, XKore 1, 330 Flee | Against 1,200,000 HP and Fire 2, the boss died 295 s after the first wall request. Ten swaps had medians of 293 ms from send to confirmation, 197 ms from step to arrival, and 64 ms from arrival to offensive cast. |

## Attack approaches and interrupted steps

In Hard Cisterna on OpenKore `efbab6e52`, a Thief Bug Egg started ten cells
away with a nine-cell attack range. OpenKore resumed Water Ball on the boss
0.73 s after the blocked approach. The server confirmed a replacement at the
meeting cell before the step; the Wizard then selected the egg and used
Napalm Vulcan 5 from that wall.

In a Maya XKore 1 run with plugin `2171b9f`, OpenKore `efbab6e52`, 380 Flee,
and `hits 11`, Heal was requested 90 ms after a defensive step request. The
server stopped movement at the original cell 20 ms later. The plugin retried
after 6.62 s, while OpenKore dropped the target and attempted to teleport.
A later `hits 20` run completed six swaps. These observations do not prove
Heal caused the interruption or that its timing is universal.

A controlled server probe reproduced the sequence by sending Heal after the
movement acknowledgement. Before the fix, retry took 6.54 s and protected
arrival 6.77 s; after the fix, those times were 0.62 s and 0.96 s. In a
separate automatic-attack run, the wall was confirmed 0.25 s after its
request, followed by the first step at 0.56 s, interruption at 0.59 s, retry
at 1.18 s, protected arrival at 1.42 s, Cold Bolt request at 1.48 s, and
damage at 2.05 s. The probe selected the target, injected attack observations
to age the wall, and held the attack slot until Heal was requested. The server
supplied wall, movement, healing, and damage events; arrival used OpenKore's
finished movement estimate.

A refactoring check used the same probe with the plugin working tree based on
`684134234b`, OpenKore `efbab6e523`, rAthena lab `c8a929d5e0`, 32-bit Perl
5.12, and XKore 0. The retry took 0.62 s, protected arrival 1.07 s, and the
next attack was requested 0.09 s after arrival. The server reported damage.
In a separate one-off comparison using seed `430821`, 1,200 generated states
produced matching planner actions and coverage results before and after the
refactoring.

For the subsequent recovery changes, a local XKore 0 probe on OpenKore
`efbab6e523` and rAthena lab `c8a929d5e0` manually created a replacement
wall and injected nine attack observations. After the guarded Cold Bolt was
denied on the first wall, the character stepped onto the confirmed replacement
and the server reported damage. A separate probe confirmed the same early
rotation for guarded Heal, followed by a server-confirmed heal. Another
probe confirmed that an alternative skill passing self conditions but limited
to a different monster did not prevent the step or subsequent damage.
Separate displacement probes used a passive egg, a manually commanded walk,
and simulated engagement: `auto` returned to
an unoccupied wall when one step was estimated at 0.15 s versus 0.25 s for
the previous confirmation, and cast underfoot when five steps were estimated
at 0.75 s versus 0.25 s. With another character occupying the old wall,
`return` fell back to a new cast, which the server confirmed.

## Multiple attackers and hostile skills

Controlled XKore 0 probes used OpenKore master `a7cfa512f7`, rAthena lab
`c8a929d5e0`, and 32-bit Perl 5.12:

- Two passive eggs represented different monster profiles. The fixture marked
  both as engaged and injected nine incoming attack observations. With the
  positioning profile set to `hits 100` and the other attacker to `hits 20`,
  the current wall's effective limit was 20. OpenKore selected the other
  target; the plugin stepped onto an already confirmed replacement and the
  server reported Cold Bolt damage. This validates the integration, not the
  eggs' real combat behavior.
- A second character cast Land Protector over the Wizard. With a passive
  egg present, the plugin requested a wall outside the reported ground units;
  the server confirmed it before the requested step and the character arrived
  on it. The same probe also passed on the lab's OpenKore `efbab6e523`.
- In isolated PvP, Spell Breaker interrupted a 2.236-second Safety Wall cast.
  Its unknown lock estimate remained four seconds; the plugin retried after
  3.03 seconds and the server confirmed the wall 2.26 seconds after the retry.
- Jupitel Thunder displaced the Wizard two cells from a confirmed wall. The
  plugin requested a wall underfoot after 0.12 seconds; that cast was interrupted.
  It retried 3.12 seconds later and the server confirmed the new wall after
  another 0.25 seconds. A passive egg's engagement was simulated for the probe.

In a separate XKore 1 recording on the lab's OpenKore `efbab6e523`, a Wizard
with 380 Flee faced GTB and Maya together. After Land Protector appeared under
the Wizard, the server confirmed an outside wall 0.58 seconds after its
request; the step was requested 0.59 seconds later. A GM interrupted a
level 1 Safety Wall with Spell Breaker. OpenKore requested Quagmire 1.07
seconds later, and a level 10 replacement was confirmed after 7.95 seconds.
The Wizard died to Maya's 5,750-damage Grand Darkness before stepping onto
that replacement, so the test did not confirm protected arrival after the
interruption.

Automated tests additionally exercise expired old walls, unreachable cells,
Land Protector visibility, mixed attacker budgets, timing-sample cancellation,
and `hold` damage estimates. Server results depend on the encounter and rules.
