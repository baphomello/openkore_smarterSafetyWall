# Development plan

[Back to the README](../README.md) · [Architecture](architecture.md)

## Next

- Explore an OpenKore API for temporarily deferred attack slots, replacing
  the plugin's compatibility handling of the no-method timeout.
- Explore an OpenKore hook after target eligibility checks so early wall
  rotation can rely on attack selection without mirroring those checks.
- Compare wall request, confirmation, arrival, and subsequent skill times
  across maps and profiles, including time spent waiting on a prepared wall.
- Obtain a batched `09CA` capture from a server that sends batches natively,
  to complement the controlled replay.

## Validation history

See [Validation](validation.md) for the recorded scenarios and measurements.
