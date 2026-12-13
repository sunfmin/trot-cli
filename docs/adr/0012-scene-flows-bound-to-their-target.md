# A scene flow is replayed on a host of its target

The owner decided it (2026-12-13, control session): “这个不是快速开发反馈和高保真画面评审两个区别。如果做 iOS 的话，一定要用 iOS host.如果做 Mac 的话，用 Mac 的 host。” The target platform picks the host at every stage, development included, with no fallback, virtual machine or simulator.

The Moonlight Protocol binds a session to a target and tells the runtime of each frame ([its ADR 0006](https://github.com/sunfmin/moonlight-protocol/blob/main/docs/adr/0006-target-and-runtime.md)); tide-xcode's hosts render it ([its ADR 0007](https://github.com/sunfmin/tide-xcode/blob/main/docs/adr/0007-native-host.md)). Codex, for the owner, chose one ledger and one semantic script over a script per platform. This holds within ADR 0009.

- **A scene flow names its target**: a platform and device family, such as `ios` on an `iphone`, in its definition. A flow without one is bound to no host and runs as before.
- **A bound run opens on a host of its target alone**: the session is taken only when the provider answers that target and a runtime of its platform and family on device. No such host, a provider older than profile 1.2, or another target or host ends the run `setup-failed`, the session deleted; it never falls back to another engine, host or simulator.
- **The run is held to that host throughout**: every scene state must carry the bound target and runtime, and each picture is a Capture judged by the protocol's `verify`. Any other host ends the run `setup-failed`: no finding gets a result and no picture is handed on.
- **A pass is its target's**: flows of several targets share one script. A replay record keeps where its run took place, and one of another target, or of none, counts for nothing.
- **A recording keeps where it was rendered**: a host that changes during it is refused. Its target binds a flow only when it ran on a host of that target.

## Considered Options

- A script per platform: the same actions twice, drifting apart.
- Judging the host by a picture's size: a Mac draws an iPhone's pixels exactly.

## Consequences

A bound flow's product pins a `moonlight-protocol` of profile 1.2 or later; `doctor` says so. TodoTide's replays drawn with AppKit for mobile keep their actions and prove nothing of iOS. Undo: an ADR superseding this one; `target` goes.

Amended by [0013](0013-a-target-may-accept-compatibility-mode.md): a target may accept its platform's compatibility mode where its flow opts in.

Amended by [0014](0014-one-recorded-script-serves-every-target.md): a recorded script selects its variant by the recorded locale and appearance, never its size, and a flow recorded into a script another flow names keeps it.
