# A scene flow's script is recorded from a Moonlight trace

The worker of the scene engine decided it (2026-12-13), for the owner, within ADR 0009: the owner asked in the control design session to import "semantic actions, preconditions, expected states and outcomes observed in Moonlight", to redact sensitive inputs for a safe fixture substitute, and ("全部按推荐。") left how open; the owner's comment on the work asked first to "make the engine boundary explicit for existing users before adding this provider".

- **The engine boundary is one `match`**: what a flow's engine decides (its packages, whether its runs go beside each other, whether it leases a simulator, what a run starts and hands the script as `driver`) is a method of `Engine` or a `match` on it, never a comparison with one engine. A new engine fails to compile wherever it is not answered, and the web and leased iOS engines answer as before.
- **A trace is the profile's own messages**: JSON lines, each `moonlight:scene.action` event as BiDi sent it and an Inspect as its Classic response; any other line is skipped, so a wire log reads as a trace. One flow is the actions of one provider session, from one scenario and variant.
- **`explore record` writes the flow's script, nothing else**: the trace stays where Moonlight keeps it; no new flow store. The script selects the trace's scenario and variant, sends each input to the control of its semantic ID, found anew for each input, and asserts the value and traits of each control the inputs changed, as the last inspection saw them. A press recorded at a point goes to the control it hit, wherever that is now. The test names a finding of the flow, so the trial inverts each assertion as any script's.
- **A sensitive input is never written**: an input the provider redacted, or into a control it marks secure, takes the fixture's own text from `--substitute`; without one, or with one for no sensitive input, recording is refused.
- **A target must be one control**: a semantic ID two controls carry in the trace is refused at recording; at replay, a control gone or carried by two cuts the flow off, the message naming the ID.
- **The profile is the product's package**: a recorded script takes the profile's extension commands from the product's `moonlight-protocol`, pinned at a whole commit id; `doctor` holds it so. trot-cli keeps only the major version it asks a provider for.

## Considered Options

- Asserting each action's outcome as it happens, from the provider's events: the replay would subscribe over BiDi, which WebdriverIO's `attach` does not open; the inspection after the last input holds the same changes.
- Comparing pictures: the profile's fixture draws the same picture of a wrong outcome; the state of the controls tells them apart.
- Keeping traces in the ledger: a second store of the flow beside its script.

## Measured

On the Studio, 2026-12-13, with the profile's reference provider (moonlight-protocol at `bf44861`) standing in for the app: three recorded scene flows replayed green beside each other in 1 s, a trial of four inverted assertions in 2 s, and the ten scene tests in 5 s.

## Consequences

A scene product pins `moonlight-protocol` beside `@playwright/test` and `webdriverio`. A recorded script asserts the text of the variant it was recorded in. Undo: an ADR superseding this one; `explore record` and the `scene` engine go, the other engines as before.
