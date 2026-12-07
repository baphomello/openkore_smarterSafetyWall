# Mechanics

[Back to the README](../README.md) · [Configuration](configuration.md)

The plugin uses rAthena Renewal as its reference for wall lifetime and
protection. Your server can use different skill values and combat rules.

## Safety Wall reference

| Rule | rAthena reference |
| --- | --- |
| Range and lifetime | 9-cell cast range and 5 seconds of lifetime per skill level. |
| Cast requirements | One Blue Gemstone and 30–40 SP, depending on level. |
| Hit limit | Skill level plus one. |
| Renewal damage pool | 300 × skill level + 65 × (INT + base level) + max SP. |
| Covered attacks | Short-range physical attacks. Magic and ranged attacks can still deal damage. |

See the [Renewal skill database](https://github.com/rathena/rathena/blob/6b917c1808cc93c65f27f47079b2c58a11df7c6c/db/re/skill_db.yml),
[pool and hit limit](https://github.com/rathena/rathena/blob/6b917c1808cc93c65f27f47079b2c58a11df7c6c/src/map/skill.cpp#L5785-L5790), and
[damage handling](https://github.com/rathena/rathena/blob/6b917c1808cc93c65f27f47079b2c58a11df7c6c/src/map/battle.cpp#L1440-L1473).

## How the plugin estimates protection

OpenKore can receive the same zero-damage result for a dodge and a block.
The plugin counts these ambiguous results while standing on its own wall
and records skills separately. Explicit Lucky Dodge results contribute only
to the incoming attack rate. Known bypass skills are excluded; configure that
list for your server in [Configuration](configuration.md#global-settings).
The configured `hits` is an estimate based on the wall's observed attacks.

- A listed monster known to have attacked the character takes priority over
  a merely engaged or idle listed monster; distance breaks ties. A `hold`
  strip and its anchor progress are retained for the same actor
  and map for two seconds after it disappears from view. Character death or
  a map change clears the selection.
- For multiple attackers, each wall uses the smallest `hits` budget among the
  selected monster, known nearby attackers, recent attack sources, and sources
  that already produced an ambiguous hit on that wall. Unlisted or unknown
  sources use the wall level plus one. The attack rate includes observed
  incoming attacks other than known bypass skills. `hold` uses the largest
  configured or observed damage for each expected attack, since consecutive
  damaging skills cannot be ruled out. These are estimates, not guarantees:
  packets can be ambiguous, some attacks bypass Safety Wall, and the server's
  actual rules can differ.
- A wall's age starts when its ground unit first appears to the plugin, even
  when AI is manual or off.
- The reported wall level takes precedence. When it is missing, the plugin
  uses the level of its pending request on the same cell. When both sources
  are missing, it estimates the wall at level 1.
- A settings reload preserves wall observations, recorded timing, rejected
  cells, and pending actions. The hold strip is selected again for the new
  settings. If validation fails, the last valid settings stay active. A wall
  already present at initial load starts at half its estimated lifetime.
- The planner can prepare a replacement after half the estimated lifetime
  or attack budget, using the first threshold it reaches.
- An unvisited replacement with no recorded hits is not charged for future
  attacks before entry. An inherited or previously occupied wall keeps the
  conservative entry check, preventing repeated swaps under heavy pressure.
- When an attack route would leave protection, OpenKore can pick another
  target while that approach is deferred. If OpenKore's chosen attack cell
  is a short direct step allowed by the current pattern, the plugin can
  prepare it at the usual replacement threshold and step onto it after
  the server confirms the wall. Reaching a new cell, target movement, or
  loss of viable protection makes the target eligible for selection again.
- The plugin does not veto `runFromTarget` retreats. After the server confirms
  movement to the requested retreat destination,
  it tries to protect the new position instead of returning to the old wall.
  If the position or resources cannot support protection, OpenKore retains
  control; configured `hold` restrictions still apply.
- Placement skips Safety Wall cells, the 3 × 3 Pneuma footprint, and visible
  Land Protector ground-unit cells. If the character is on Land Protector,
  the planner tries an eligible existing wall or prepares one outside the
  observed area before stepping onto it. If the nearest eligible cell is
  outside cast range, it can walk there first. It yields if no compatible
  action is available. Only reported ground-unit cells are known; custom
  server rules and effects outside visibility may differ. While
  the character stands on a visible Safety Wall cast by another player,
  the plugin leaves combat and movement to OpenKore. It resumes planning
  when the character leaves the cell or the wall disappears. Coverage
  estimates use the character's own walls. A position
  or generic rejection of the pending Safety Wall excludes its cell for
  ten seconds on the current map. Failed requests use a bounded retry delay
  while OpenKore can continue combat.
- When the server acknowledges a defensive step and then stops the character
  on a different cell, the plugin replans after any active skill lock. It
  does not interrupt healing. Repeated interrupted steps use a short,
  bounded retry delay and let OpenKore act during that pause.
- After a recently protected, engaged character changes cell, recovery can
  continue for up to five seconds on the same map and against the same
  selected monster even if the old wall disappears or the monster is outside
  activation distance. A monster moving away on its own does not start this
  grace period. Recovery still requires a reachable, eligible destination.
- For `kite` and `around`, the planner reserves the attacks expected during
  a step plus `spareHits`. A zero-damage skill hit can mark the current wall
  as spent immediately. `hold` uses the hit budget, projected damage pool,
  and age when deciding whether a wall can outlast a cast or step.
- A guarded skill reserves its measured lock as well as time for movement
  and any cast needed to prepare a replacement. Available walls and the
  estimated attack rate can change whether a cast fits. If a guarded attack
  or self skill is denied and OpenKore has no observed alternative action,
  the plugin can step onto a confirmed replacement early when it can cover
  that skill. Queued skills, available attacks, target conditions, and
  cooldowns take precedence. Timed `autoCombo` windows retain the normal
  replacement timing. If no protective action or replacement is feasible,
  the guard yields to OpenKore. When a veto delays an otherwise eligible
  attack, the plugin keeps OpenKore's no-method timeout from dropping its
  target; normal target eligibility and other give-up rules still apply.
- The adapter tracks an announced cast until matching completion,
  cancellation or a bounded wait after the announced cast time. A ground cast stays active while
  periodic hits from an older field arrive. For the Renewal action animation,
  it uses the reported attack motion plus the 100 ms minimum motion at
  190 ASPD alongside the server's post-delay status. Interrupted or rejected
  casts do not become completed skill-lock samples. A confirmed cast is a
  lower bound; an observed post-delay extends the sample. An unobserved short
  cast does not replace the existing estimate on its own.
- Wall requests are not started while known Silence, Stun, Freeze, Sleep, or
  completed Stone Curse statuses prevent casting. Stun, Freeze, Sleep, and
  completed Stone Curse also suspend defensive steps and the plugin's combat
  gates; Silence alone still permits movement to a confirmed wall. An
  unconfirmed action that becomes impossible is abandoned without imposing a
  retry penalty. When AI is manual or off, the plugin does not gate OpenKore's
  target or skill slots. OpenKore's mute flag also prevents a wall request;
  a request that is not enqueued uses the usual retry delay.

## Water Ball

At level 5, Water Ball checks a 5 × 5 area centered on the caster. Its
volley can keep the character busy after the cast ends. Water Ball's own
cast and damage packets define that window. Each hit keeps it open for
the reported action delay or 250 ms, whichever is longer. The minimum
spans the 150 ms hit interval in rAthena.

Map data and server checks can disagree, but a generic Water Ball failure
does not prove a cell is dry. After three such failures on a map-water cell
within ten seconds, the plugin temporarily favors another water cell for
15 seconds. A successful Water Ball clears the observation, as does a map
change. A settings reload preserves it. The uncertain observation does not
prohibit the skill or change the map's water-footing requirement. If a safe
replacement is available, it can be prepared before the ordinary halfway
threshold and used after server confirmation.

See [Water Ball's layout](https://github.com/rathena/rathena/blob/6b917c1808cc93c65f27f47079b2c58a11df7c6c/db/re/skill_db.yml#L3399-L3474)
and [volley timing](https://github.com/rathena/rathena/blob/6b917c1808cc93c65f27f47079b2c58a11df7c6c/src/map/skill.cpp#L3761-L3788).

## Planner estimates

| Estimate | Value and purpose |
| --- | --- |
| Wall step | Up to 2 cells, with 1.5 seconds reserved for movement. |
| Placement search | Up to 15 cells. Before engagement the planner keeps ordinary standing positions within 12 cells of the target. |
| Attack rate | Counts relevant incoming attacks over up to 5 seconds since the oldest retained attack, with a 1-second minimum observation interval. This responds to early bursts; it cannot predict future attacks. |
| Skill lock | Longest of the last 8 observations, bounded by any configured `skillLock`. Without either, use 4 seconds. A server-confirmed long cast is retained; unconfirmed samples over 10 seconds and interrupted or rejected casts are discarded. |
| Hold | At least 3 cells for a normal strip, up to 5 by default. The hold cast check allows 1 second for recovery. |
| Wall hug | At least 3 cells in the wall segment. The length score stops increasing at 60 cells. |
| Update interval | Poll every 0.15 seconds, with an immediate check on the first AI cycle after a lock clears. Hooks share a plan for matching state within a cycle. |
| Confirmation window | A requested wall gets its estimated cast duration plus 2 seconds. A matching server cast announcement can extend that deadline. A defensive step gets 1.5 seconds or the estimated recovery walk time, whichever is longer, plus 2 seconds. |
| Cast result | A non-instant cast waits up to 0.5 seconds after the announced time for a matching completion or cancellation. A matching result releases it sooner. |
| Retry delay | A rejected or overdue action starts a 3-second retry delay. Consecutive failures double that delay up to 24 seconds. A confirmed wall or map change resets it. |
| Interrupted step | The first acknowledged interruption can be replanned immediately after the skill lock. Further interruptions wait 0.5, 1, 2, then at most 4 seconds; arrival or a map change resets this delay. |
| Recovery | `auto` compares the server-reported walk time per cell, including 1.4× diagonal steps, with the longest of the last 8 confirmed wall request-to-confirmation times. Before any observation it uses the estimated Safety Wall lock; without a walk speed it assumes 0.12 s per cell. |
