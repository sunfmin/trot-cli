# One tool for flow-regression QA in one worktree

The owner decided it (2026-12-07, control center). A product needs its main flows replayed before each release. theplant/trot does that only from a Claude main session: each replay starts a round that adds a git worktree, makes a branch and merges it back. A factorium worker works one issue in one worktree on one branch, and may do none of that.

- **First user**: a factorium worker; a person may use it, it is not designed for one.
- **Its own tool**: trot's concepts, no dependency on or compatibility with trot; trot's ledger is neither read nor written.
- **Engines**: web explores with the Playwright CLI (headless, one session per worker) and replays as Playwright Test .spec.ts. iOS runs Appium 3 and the XCUITest driver for exploring and replay alike: what was explored is what replays. Orca's browser and simulator are not used (no replayable artifact; a desktop-app dependency); claude-in-mobile was not taken (WebDriverAgent underneath, recordings capped tool-call logs with no assertions).
- **Simulators** are leased from agent-xcode's pool, never booted by trot-cli.
- **The product starts** by `qa/up.sh <port>`: trot-cli picks a free port, waits for 127.0.0.1:<port>, stops the process group after.
- **Every defect ends** fixed on this branch with a replay red before and green after, filed as an issue (number recorded), or withdrawn with a reason.
- **Re-exploration's** "revamp or broken" the worker decides with its basis, kept as a decision the owner may overrule; suggestions are not asked one by one.
- **lightbox** alone holds screenshots, visual baselines and the owner's verdicts on them. The app's flow list is trot-cli's, and lightbox.flows.json is generated from it. Text suggestions go to lightbox once it has a text item, and stay in the ledger until then.
- **Release**: the product's `[cut]` replays every flow before release; red stops it.
- **Heavy runs** are wrapped by the worker in `factorium worker exclusive`; trot-cli knows nothing of factorium.

## The ledger

The ledger is JSON under the product's `qa/`, committed with its code: per flow a directory of its definition, findings and decisions, schema-checked on every read and write; a write is whole (beside the file, renamed over it) and idempotent.

Screenshots are never in the ledger, and `trot-cli check` names one there. Run artifacts go under `~/.cache/trot-cli/`. A defect or baseline not withdrawn is named in its flow's script, and a name in a script is a finding of that flow, so `check` in a product's gate keeps script and ledger in step. trot-cli carries no Node: the product pins Playwright or Appium in its package.json, and `doctor` checks it.

## Considered Options

The options and why are in the control center's record of 2026-12-07.

## Consequences

Undo: an ADR superseding this one.
