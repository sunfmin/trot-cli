# A flow names the features its simulator needs

Amends [0006](0006-ios-flows-on-leased-simulators.md), whose lease named no feature. simhangar trims its simulators of system services, and a lease turns a feature's on only when it names the feature. imealagent's flows that open the system photo picker were cut off at their first photo (2026-12-25): the picker's grid never came, the photo library's service being off.

Decided by a trot-cli worker for the owner, 2026-12-25; the issue left open whether the flow or the product says it.

- **The flow says it**: `needs` of its `flow.json`, simhangar's own names (`photos`), set by `explore begin --needs`. Each run of the flow leases with them; a flow without any leases as before.
- **An exploring session has the needs of every iOS flow of the ledger**, as it is the repository's and no one flow's.
- **simhangar alone knows which names there are**: trot-cli keeps no list, and an unknown one ends the run with simhangar's refusal.

## Considered Options

- One list for the product: every flow would wait for what one needs (a `photos` lease takes 7 to 17 s), and a trial leases once per run.
- `ios session start --needs`: the fact again, outside the ledger.

## Consequences

A flow's `needs` are no part of its script's fingerprint: changing them asks for no new trial. Undo: an ADR superseding this one; `needs` goes.
