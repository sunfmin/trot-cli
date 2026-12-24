# Glossary

The words of trot-cli, as its help, code and ledger use them.

- **flow**: one path through the product a user takes, such as buying what is in the cart; a directory of the ledger, replayed by its script.
- **title**: a flow's name in the product's own words, as lightbox shows it; its name is its directory's.
- **step**: one point of a flow: the **screen** it is on and the **state** it is in there, a screen state as lightbox's manifests name it, with a name and one line on it. A script **pictures** it: attaches a screenshot named `[step:<name>]`.
- **labels**: the flows' titles and descriptions and their steps' names and descriptions, all of a ledger in one **language**; a screen and a state are the code's own names, no labels.
- **flow file**: lightbox.flows.json, the product's flows as lightbox reads them, generated from the ledger.
- **finding**: what exploring or a replay saw of a flow: what should hold, what was seen, its repro and its status history. Of three types: a **defect** (what should hold does not), a **baseline** (what holds now, kept so a change is seen), a **suggestion** (what could be better, nothing broken). Not `doctor`'s findings, which are what to fix before trot-cli can run.
- **severity**: how bad a defect is, **P1** (worst) to **P3**.
- **repro**: the steps that make a finding seen again.
- **ledger**: the flows, findings and decisions, JSON under the product's `qa/`, committed with its code. Screenshots are lightbox's, never the ledger's.
- **decision**: a choice taken for a flow and kept in the ledger: who, what, the options, the choice and why, how to undo it; the owner may overrule it.
- **script**: a flow's executable replay: a Playwright Test .spec.ts, which drives a browser's page, for iOS the app through Appium, or, for a scene flow, the app through its provider. It names each finding it asserts as `[finding:<id>]`.
- **assertion**: one `expect` in a script's source, however often it runs; it asserts the findings its test's title names.
- **explore**: driving the product by hand (the Playwright CLI, Appium, Moonlight for a scene) to learn a flow or find what is wrong, before there is a script.
- **session**: of the leased engine, Appium driving the product's app on a simulator **leased** from simhangar's pool; a run has its own, and the agent exploring starts and stops one.
- **need**: a feature of simhangar's (`photos`) a flow has its leased simulator turn on, named in its flow.json; a session has those of every iOS flow.
- **WDA**, WebDriverAgent: the runner Appium drives an app through, built once and reused.
- **engine**: what drives a flow's script, named in its flow.json: `playwright` (web), `appium` (iOS on a leased simulator) or `scene` (a provider).
- **scene**: the views of one app window a provider serves, set to a named scenario; a **scene flow** is driven there, on no simulator.
- **provider**: the part of the product, beside its app host, that serves the Moonlight Protocol's WebDriver profile itself, as tide-xcode's does; a scene run opens one **provider session** on it, isolated from any other.
- **target**: the platform and device family a scene flow is replayed for, as the Moonlight Protocol names them, such as `ios` on an `iphone`; a flow that names one is **bound** to it, and runs only on a host of it. A **pass** is its target's: a record of another target, or of none, counts for nothing.
- **runtime**: the host a scene actually ran on, as its provider observed it: platform, device family, environment and OS version. It **serves** a target when platform and family match and it runs on device, never in a simulator or a virtual machine; another family's **compatibility mode** (an iOS app on an Apple silicon Mac) serves only a target that **accepts** it, by its flow's opt-in. Where a run or recording took place is its **provenance**, unknown when its provider told none.
- **trace**: what Moonlight recorded of a scene flow, JSON lines of the profile's own messages: each action with its outcome, and an inspection of the scene after the last; `explore record` writes the flow's script from it.
- **recording**: what a Moonlight live session hands out of its actions, `moonlight.recording`: the scenario and variant it started from and each action with its outcome, a redacted one without its text; `explore record --recording` defines a scene flow from it, a step per action.
- **substitute**: the fixture's own text a recorded script types for an input the trace redacted, never a real one.
- **semantic ID**: the id the app gives a control, the same across renderings, locales and orders; a repeated row's is derived from its item's identity.
- **replay**: running a flow's script against the product, started by qa/up.sh.
- **beside each other**: several runs at once, each on a start of the product of its own; only web and scene runs, and only where qa/up.sh says it may run **several at once**.
- **replay record**: a flow's replay.json in the ledger: its last replay's verdict and the commit it ran on, and each finding's last result (passed or failed) with its commit, so the next replay answers it fixed or regressed, and its **red**, the commit of the last replay that saw it fail.
- **end**: how a defect stops being open: **fixed** (`fix done`, a red on an earlier commit then a green on this one), **filed** (`fix filed`, its issue recorded) or **withdrawn** (`finding withdraw`, its reason given). An **open defect** has none.
- **trial run**: running a script just written or changed, before it guards anything: once plain, then with each assertion **inverted** (its opposite asserted) to see it red. A script that passed is **tried**; changed since, it is not.
- **revamp**, **broken**: why a flow was cut off: the product changed on purpose, or it broke.
- **verdict**: how a replay ended: **green** (every assertion held), **red** (one did not), **cutoff** (an action failed before the assertions after it: the flow no longer walks), **setup-failed** (the product or the device never got ready, so nothing was asserted).
