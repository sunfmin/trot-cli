# A scene flow is defined from a Moonlight recording

The worker of the recording issue decided it (2026-12-13), for the owner, within ADR 0009: Moonlight's live sessions hand their actions out as a recording, `{"kind": "moonlight.recording", "version": 1, "scenario", "variant", "actions": [ActionRecord…]}`, and keep no flow ([Moonlight's ADR 0003](https://github.com/sunfmin/moonlight/blob/master/docs/adr/0003-remote-sessions.md)). The issue asked for one step per action, its expected outcome from the record's, and the text of a redacted action from a fixture, never the recording.

- **A recording defines the flow**: `explore record --recording <path|->` writes the flow's `flow.json`, engine `scene`, one step per action (named by its place, kind and control, described by its outcome, on the scenario's screen) and its script. A new flow takes `--title`, `--description` and `--script`; a flow of the ledger keeps what is not given, its steps rewritten. `--finding` names the finding its assertions assert, registered as a baseline when the flow has none of that id.
- **Each step asserts its recorded outcome**: the script inspects the scene before and after each action and expects the controls whose value or traits changed, the control typed into among them, and the one focused, as Moonlight works an outcome out. An outcome other than recorded is red.
- **A redacted text is in no file trot-cli writes**: the recording has none; the script types the fixture's own from `--substitute`, which the ledger never holds. Without one for each redacted input, or with one for none, recording is refused, as from a trace (ADR 0010).

## Considered Options

- Asserting only the end state, as from a trace: the recording has no inspection, and each step's outcome is what the owner saw.
- Keeping the recording in the ledger: a second store of the flow.

## Consequences

The steps' names and descriptions are trot-cli's words, not the ledger's language: rename them by recording again. Undo: an ADR superseding this one; `--recording` goes, `--trace` as before.
