# Scene flows on a provider, beside the leased iOS engine

The owner decided it (2026-12-13, control design session): an app tide-xcode makes is developed and tested on no simulator ([its ADR 0002](https://github.com/sunfmin/tide-xcode/blob/main/docs/adr/0002-scenes.md)), driven through the WebDriver profile its provider serves itself ([the Moonlight Protocol](https://github.com/sunfmin/moonlight-protocol/tree/main/docs/adr)). The worker of the scene issue chose for the owner a third engine over changing the iOS one, so ADR 0006 stays the leased engine's.

- **A third engine, `scene`**: its script is a Playwright Test .spec.ts handed `driver`, the product's WebdriverIO attached to the run's provider session, as ADR 0006 hands one. So `qa/`, the ledger, findings, steps and their pictures, the trial and its inverted assertions, the labels and the handover of pictures and the flow file to lightbox are the other engines' (ADRs 0005, 0008).
- **A provider session of its own for each run**: `qa/up.sh <port>` starts the provider, and trot-cli opens one session at 127.0.0.1:<port> on the profile's version before the script joins it. It deletes the session and stops the product's group however the run ends: done, failed, or interrupted. Scene flows go beside each other as web flows do, under the same bound (ADR 0007).
- **No simulator, Appium, WebDriverAgent or global input**: a scene run leases nothing and drives no desktop. A provider that does not answer, or not on the profile, ends the run `setup-failed` with a message naming it and the fix, as `doctor` does for a scene flow, and writes no finding; it does not fall back to the leased engine.
- **Controls by semantic ID** ([the profile's ADR 0002](https://github.com/sunfmin/moonlight-protocol/blob/main/docs/adr/0002-scene-boundary.md)): a scene script finds an element by its semantic ID, a repeated row's derived from its item's identity, not by its label, place or a handle kept across a reload. Each step's action is a typed one of the profile, and its expected outcome an assertion on the controls it names. A replay holds after the rows reorder or the locale changes.

## Who does what

In [Moonlight](https://github.com/sunfmin/moonlight) a flow is explored and recorded. trot-cli makes it a ledger flow and script, keeps it and replays it. The provider of tide-xcode, beside its Swift host, serves the profile ([its ADR 0004](https://github.com/sunfmin/tide-xcode/blob/main/docs/adr/0004-remote.md)). The profile is defined once, in the Moonlight Protocol; trot-cli copies none of it.

## Considered Options

- The iOS engine switched to the provider in place: the flows on leased simulators would lose their engine.
- An Appium adapter in front of the provider: Appium and WebDriverAgent again, which the provider makes needless.

## Consequences

A scene product pins `@playwright/test` and `webdriverio`, no Appium. Undo: an ADR superseding this one; the leased engine and the ledger are as before.
