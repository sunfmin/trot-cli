# Runs go beside each other where the product says so

The tech lead decided for the owner (2026-12-08) that a trial's inverted runs and a replay's web flows run at once, each still on a product started anew, "only where the product says so, because an up script that shares a database between two runs would fail trials at random". The worker of that issue chose the form and the bound.

- **Only where the product says so**: a web flow's inverted runs, and a replay's web flows, go beside each other when its up script has the line `# trot-cli: several at once`; without it, never two at once.
- **At most six are up at once**, however many runs there are.
- **The same answer either way**: answers, records and refusals are those of the runs one after another, in the same order, but for times, paths and ports.
- **No port is given twice** by one trot-cli: the product listens on its port only some time after it was picked.
- An iOS flow still runs alone (ADR 0006), after the web flows that go beside each other.

## The bound

Measured 2026-12-08 on lightbox, 18 cores and 64 GB with other work running: `trot-cli explore done --flow <flow>`, 12 runs each, one trial per cell; in brackets the mean of the 1-minute load. All passed.

| at once | compare-versions | look-at-pictures |
|---|---|---|
| 1 | 353 s (28) | 358 s (21) |
| 2 | 256 s (45) | 175 s (9) |
| 3 | 176 s (40) | 140 s (13) |
| 4 | 173 s (46) | 106 s (8) |
| 6 | 97 s (41) | 102 s (23) |
| 8 | 93 s (32) | 86 s (18) |

Eight gained little over six for two more products and browsers.

## Considered Options

- An option on each call: it is the product's fact, and each caller would have to know it.
- A file of its own under `qa/`: whoever changes the script would not see what it claims.

## Consequences

The line is a claim trot-cli cannot check, and a false one fails trials at random. lightbox's own script was one: its server ends when its binary is replaced, which each start's `cargo build` does, so for the table each start ran a copy. A line misspelt is not told, only slow. Undo: an ADR superseding this one.
