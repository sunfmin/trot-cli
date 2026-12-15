# A recorded script keeps its variant's id per target

Amends [0014](0014-one-recorded-script-serves-every-target.md), whose script selects the first variant of the recorded locale and appearance. tide-xcode now gives each variant an `id` beside the profile's fields, such as `iphone-6.3-light-en-large` ([its ADR 0028](https://github.com/sunfmin/tide-xcode/blob/main/docs/adr/0028-variants-a-session-lists.md)). It names the display, so a script that selected by it served one target again; it alone tells two text sizes of one display apart, so a script that dropped it would replay a recording made in `accessibility3` at the base size.

Decided by a trot-cli worker for the owner, 2026-12-15, as the issue filed of it asked: the id matters only where two variants of a session fit.

- **An id tells apart only variants that both fit**: a recorded script keeps the id recorded on each target, and selects by its session's target's where several variants fit the recorded locale and appearance; one that fits alone is selected whatever its id, and the first where no id was recorded on that target.
- **Flows of one target share a script in one variant**: a recording of another id than the script keeps for its target is refused `bad_trace` while another flow of that target names the script.

## Considered Options

- Reading the text size out of the id: its form is the provider's.
- The id in each flow's `flow.json`: the script would need it handed to each run, and the ledger a new field, for one line of the script.

## Consequences

What a shared script opens with is written anew by each recording, its test kept. A recording that adds a target's id changes the script, so each flow naming it needs its trial again. Undo: an ADR superseding this one.
