# How a defect ends fixed, filed or withdrawn

The worker of trot-cli's fix issue decided it (2026-12-07), for the owner, within ADR 0001: the issue asked that every defect end fixed (red then green), filed, or withdrawn, and that the tool name each one left open, and left how open.

- **`fix done` takes only a red, then a green**: it refuses a defect no replay recorded red on a commit before this one (an ancestor of it, by git), and one still red on this commit; then it replays the flow on this commit and records the defect `fixed` only when that replay sees it pass.
- **The red is kept in the replay record**: each finding's entry of `replay.json` keeps `red`, the commit of the last replay that saw it fail, after later replays see it pass; so a `replay` run after the fix does not erase the red the fix is proved against.
- **A filed defect turns fixed by a replay**: `fix filed` records the issue `<checkout>#<n>` as the defect's `filed` change; a later replay that sees it pass writes its `fixed` change. An `open` defect a replay sees pass stays open: only `fix done` proves it.
- **`check --open` names each open defect**: a defect neither fixed, filed nor withdrawn is the rule `open_defect`, which `check` applies only with `--open`, for a worker's last step and for a product's gate that wants it.
- **Withdrawn stays `finding withdraw`**: the third end was there already, and keeps its command.

## Considered Options

- The red read from the git history of `replay.json`: a red never committed is lost when the next replay writes the file over it.
- `fix done` with no replay of its own, judging the last recorded one: the green would not be of the commit the fix is on.
- `open_defect` in every `check`: a product's gate would go red on every defect just found, before a worker could end it.

## Consequences

A replay that sees a filed defect pass writes its finding file, which the next replay refuses as not committed until it is. Undo: an ADR superseding this one.
