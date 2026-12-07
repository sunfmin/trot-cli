# How flows and pictures go to lightbox

The worker of trot-cli's lightbox issue decided it (2026-12-07), for the owner, within ADR 0001: the issue asked for lightbox.flows.json generated from trot-cli's flows, an import of a hand-written one, one picture per step of a replay in lightbox, and a review of a draft by the owner, and left how open.

- **A step is lightbox's step**: a screen state, as the manifests of the product's render tests name it, with a name and one line on it. Nothing is mapped: lightbox's code and trot-cli's step say the same thing, so a step carries lightbox's four fields, and a flow a `title` and an `order` beside its directory's name.
- **lightbox.flows.json is only generated**: `lightbox flows` writes it, and `check` refuses one that differs from what it would write, a missing one too.
- **The file does not say it is generated**: lightbox refuses a field it does not know, and JSON has no comment. `check`'s message says it instead.
- **An imported flow has no script**: `flow import` defines every flow of the file or none, and never over a flow the ledger has; `check` takes a flow without a script until it has findings, and `replay` leaves it out.
- **The script takes the picture**: at a step it attaches a screenshot named `[step:<name>]` by Playwright's own `attach`, which the report carries; `check` refuses a web flow's script that does not name every step, `step_unnamed`.
- **Pictures pass through the worktree**: lightbox knows a picture by its path in the repository, so they wait in .trot-cli/lightbox/, ignored by git, and are removed once handed over; the replay record keeps each one's path and version.
- **A replay outlives lightbox's refusal**: the replay records are written, and the command is refused `lightbox` with lightbox's own message and fix.
- **The owner is asked by `explore review`**: it runs the draft as it is, hands what it pictured to `lightbox review`, and answers what the owner said.

## Considered Options

- trot-cli taking the picture, by wrapping Playwright's `test.step`: it has to guess the page, and a script with two pages or a context of its own is pictured wrong.
- A header field in the file: needs a change of lightbox first; `lightbox add` refuses the file until then.
- A picture's path numbered by its step: a step put in between renames those after it, and lightbox loses their history.

## Consequences

When a render test and a replay both picture a screen state, lightbox's flow page shows the later batch's. Undo: an ADR superseding this one.
