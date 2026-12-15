# One recorded script serves the flows of every target

Amends [0012](0012-scene-flows-bound-to-their-target.md), whose flows of several targets share one script. A provider lists a scenario's variants each of its own size, an iPhone's 393×852, an iPad's 820×1180, a Mac window's 1024×720, and a session selects only one it lists. A script that selected the recording's variant, size and all, replayed on that target alone: todo-tide kept three copies of each flow's script, the same but for the test's title and that one line (seen on the Studio, 2026-12-14).

Decided by a trot-cli worker for the owner, 2026-12-14, as the issue filed of it asked.

- **A recorded script selects no size**: it selects its scenario in the first variant the session lists of it in the recorded locale and appearance, whatever its size; a session that lists none ends the test, naming the variants it lists.
- **A flow recorded into a script another flow names keeps that script**: the recording is checked against it, and refused `bad_trace` naming the first line that differs unless its actions, outcomes and finding are the script's; the test's title stays the first flow's.

## Considered Options

- A script per target: the same actions in three files, drifting apart, which 0012 rejected.
- The target's size written into each flow's script: the scripts would again differ by target.

## Consequences

A recording's width and height are kept in no script. A flow sharing a script is recorded again only with the same actions and outcomes, or under another `--script`. Undo: an ADR superseding this one; the script selects the recorded variant again.

Amended by [0015](0015-a-variants-id-is-kept-per-target.md): where several variants fit, the script selects by the id recorded on its target, and a shared script keeps its test, its opening written anew.
