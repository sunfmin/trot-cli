# How an iOS flow is explored and replayed

The worker of trot-cli's iOS issue decided it (2026-12-07), for the owner, within ADR 0001: the issue asked for iOS flows on Appium 3 and the XCUITest driver, several workers at once on simulators leased from agent-xcode's pool with a WebDriverAgent built before, and an exploring session, and left how open.

- **The simulator is always given back**: a run leases one, and releases it when it ends: done, failed, or interrupted; `ios session start` keeps its own until `ios session stop`.
- **The lease has a holder that dies with it**: a run's is trot-cli, a session's its Appium, which ends by itself after two hours. What is killed before it could release is the pool's to take back, and trot-cli releases only a device the pool says is still its holder's.
- **An iOS script is a Playwright Test too**: the config trot-cli writes hands its tests `driver`, the product's WebdriverIO attached to the run's session. So findings, steps, pictures, the trial and its inverted assertions are the web's, one mechanism, and every rule of `check` holds for both engines.
- **trot-cli makes the session, the script joins it**: the ports, the simulator and WebDriverAgent are in no script, and what the agent explored with `ios session` is what a replay runs.
- **The session is made before the app starts**: starting WebDriverAgent sends the app in front away. The product is up once its port answers and an app is in front.
- **WebDriverAgent is built by `ios wda` alone**: once per version of it and of Xcode, in the cache; each session gets a clone as its `derivedDataPath`. `doctor` names a missing one, and a run without it is `setup-failed`.
- **Each iOS flow runs alone**, on a lease and a start of the product of its own: an app keeps what the last flow did, where a browser context does not.
- **An element is found by its accessibility id, then its kind and label, then its place**: `ios screen` answers the first that finds it alone, as the selector a script takes.

## Considered Options

- WebdriverIO's own test runner: a second report to read, a second `expect` to invert, and a second way to take pictures.
- `usePreinstalledWDA`, which starts WebDriverAgent without `xcodebuild`: not what the issue names; to look at if starting a session is too slow.
- WebDriverAgent built by the first run that lacks it: workers that start together would build it together, inside a run whose time is bounded.

## Consequences

A trial leases a simulator for each of its runs. The tests of one script share the app, in order. The product pins `@playwright/test` and `webdriverio` beside Appium. It is the engine of leased simulators alone: a scene flow runs on a provider (ADR 0009). Undo: an ADR superseding this one.
