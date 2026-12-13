# A flow's target may accept its platform's compatibility mode, where the flow opts in

Amends [0012](0012-scene-flows-bound-to-their-target.md). The owner decided it (2026-12-13): tide-xcode is a demo project, not tested on physical devices, and “Mac 上的 iOS host 算数”: there, the iOS host's app on an Apple silicon Mac counts as iPhone and iPad evidence. The Moonlight Protocol's profile 1.3 lets a target list the environments its client accepts ([its ADR 0007](https://github.com/sunfmin/moonlight-protocol/blob/main/docs/adr/0007-compatibility-opt-in.md)).

- **A flow opts in by its target**: `--accept compatibility` keeps `"accept": ["device", "compatibility"]` in the flow's `target`, the only `accept` a ledger holds; `--accept device` takes it back. A flow without it runs as 0012 says.
- **An opted-in run asks for profile 1.3** and takes a runtime of its platform on its device or in another family's compatibility mode; a provider older than 1.3 ends it `setup-failed`, as it would ignore the opt-in.
- **A simulator or a virtual machine never stands in**, opted in or not.
- **Each picture keeps the environment it was drawn in**: the replay record names it with each picture, and lightbox gets a compatibility mode's as the variant `environment`, so compatibility evidence is never shown as a device's.

## Considered Options

- Relaxing the rule for every flow: every product would lose the device-only binding the owner chose for it.
- A key beside `target` in a flow's definition: two homes for one binding, and a replay record of the device-only target would count for the opted-in flow.

## Consequences

A replay record of the target without the opt-in counts for nothing once the flow opts in, and back: its pictures were evidence of another binding. Undo: an ADR superseding this one; `accept` goes.
