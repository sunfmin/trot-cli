# How a web flow is replayed and its verdict recorded

The worker of trot-cli's replay issue decided it (2026-12-07), for the owner, within ADR 0001: the issue asked for `trot-cli replay` of web flows, with verdicts per flow and finding, each recorded in the ledger with the commit it ran on, and left how open.

- **A replay runs only on a commit**: a tree with changes is refused, `not_committed`, but for a flow's replay record, which a replay itself writes.
- **The product's group is always stopped**: `qa/up.sh <port>` starts in a process group of its own, and trot-cli stops that whole group (SIGTERM, then SIGKILL after a grace) whenever the replay ends: done, failed, or interrupted.
- **The product answers within a bound** of `--up-timeout` seconds (default 60) at 127.0.0.1:<port>, or the replay ends `setup-failed` with its log's tail.
- **Each flow on a product of its own**: a replay of several flows starts the product's up script anew for each, one flow after another, as its trial did, so what one flow changes in the product no other sees. Before, all flows ran at once on one product (seen recording lightbox's own flows, 2026-12-07), and a flow could pass its trial and fail its replay.
- **trot-cli's own Playwright config.** The product's Playwright runs its scripts with a config trot-cli writes: the repository its test directory, the base URL the port, a JSON report. The product's own config is not read, so no product has to wire the port or the reporter in.
- **Cutoff or red, by the error.** A failed test whose error is an `expect(…)` is red, its finding failed with what was expected and got; any other error (an action, a timeout, a script that does not load) is a cutoff.
- **One record per flow, its history in git.** `qa/flows/<flow>/replay.json` holds the last replay: its verdict and commit, and each finding's last result with its commit, kept from an earlier replay when this one did not assert it. Earlier records are the file's git history, not more files.
- **`--flow` takes a comma list.** The help package's options take one value each, so `--flow checkout,search` names several.

## Considered Options

- The record as one file per run: the ledger grows with every release, and the last result has to be searched for.
- The product's own Playwright config with the base URL in an environment variable: every product has to wire it, and a reporter of its own changes what trot-cli reads.
- All flows on one product, in parallel (as before): faster, but a flow that changes the product's state disturbs the others, which their trials never showed.
- A product of its own for each flow, the flows in parallel: the up script is the product's and may keep state outside the port (a database file, a directory), which two at once would share.

## Consequences

A replay ignores the product's `playwright.config` (its projects, devices, timeouts); a product that needs one asks for it in an issue. Each flow costs a start of the product and of Playwright of its own: the fixture shop's two flows replayed in 2.1s on one product, 3.1s on one each (2026-12-07). Undo: an ADR superseding this one.
