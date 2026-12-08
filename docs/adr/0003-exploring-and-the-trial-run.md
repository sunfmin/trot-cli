# How a flow is explored, recorded and tried

The worker of trot-cli's explore issue decided it (2026-12-07), for the owner, within ADR 0001: the issue asked that every finding be asserted, every assertion name a finding and be seen red once, and only a script that passed its trial be replayed, and left the mechanism open.

- **Only a script that passed its trial is replayed**: `explore done` keeps the fingerprint of the script's text in the flow's trial record, and a web flow whose script has another is refused by `replay` and by `check`, `untried`.
- **The trial ends as the findings say**: each defect not fixed is red, every other finding green, nothing cut off; every defect and baseline not withdrawn is asserted, and every assertion is in a test whose title names one.
- **Every assertion is seen red once**: an assertion is one `expect` in the source, told by its place, and it must fail its test in the plain run or in one that inverts it.
- **Inverted by wrapping `expect`.** The config trot-cli writes for a trial wraps the `expect` of the product's `@playwright/test` before the script loads; the script's text is not touched. Run n inverts the n-th assertion of every test, so a trial takes as many more runs as its longest test has assertions.
- **The opposite is asserted once the assertion held.** Inverted at once, an `expect` that waits for a page to settle would find its opposite true before it settled, and stay green.
- **The product starts anew for each run**, as it does for a replay, so no run sees what another left in it. The plain run goes first; the inverted ones follow one after another, or beside each other as ADR 0007 says.
- **Exploring keeps no state of its own**: `explore begin` writes the flow's definition, the rest is read from the ledger.
- **A cutoff is decided at `explore done`**: after a replay that ended `cutoff` it is refused until given `--cutoff revamp` or `broken` with its basis, kept as the decision `cutoff-<commit>` of that replay. Old findings are reconciled by the trial's own rules: each is asserted by the new script, or withdrawn.

## Considered Options

- Rewriting the script's text, `expect(x).` to `expect(x).not.`: it needs a TypeScript parser, and misses helpers the script imports.
- A test as the unit, only one `expect` of it inverted: the others could be caught or not awaited, and guard nothing.
- The product started once for the whole trial: faster, but a product that keeps what a flow did fails the later runs.

## Consequences

An `expect` after one that fails is not reached, so not tried: a defect's assertion goes last in its test. A helper changed after the trial is not noticed, as the fingerprint is of the script alone. `expect` from another library is not seen. Undo: an ADR superseding this one.
