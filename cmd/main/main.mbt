///|
/// Who runs a command: the agent.
let by_the_agent : String = "Run by the agent"

///|
/// The binary's commands, each answering its help.
enum Command {
  Doctor
  Check
  Flow
  Explore
  Finding
  Fix
  Replay
  Lightbox
  Ios
  Help
}

///|
/// `table`'s values as an argument's: each code with its help.
fn[T : @help.Table] values(table : Array[T]) -> Array[(String, String)] {
  table.map(value => (@help.Table::code(value), @help.Table::help(value)))
}

///|
/// How long a run waits for the product, as `replay` and `explore` take it.
let up_timeout_arg : @help.Arg = @help.Arg::option(
  "up-timeout",
  help="How many seconds to wait for the product to answer, from 1 to {const:up_timeout_max}; past it the run is `setup-failed`.",
  value_name="SECONDS",
  default=@core.up_timeout_default.to_string(),
)

///|
/// What every command reads, as each command's help says it.
let reads_ledger : String =
  #|It reads the ledger under `qa/` of the product's repository at `--dir` (`.` when not given), on this machine, and writes nothing. A ledger file that breaks a rule a single file keeps (`no_ledger`, `bad_json`, `schema`, `history`, `name_mismatch`, `no_definition`) refuses it, every such rule named at once, exit {const:ledger_exit}; the file shapes are `trot-cli help ledger`.

///|
impl @help.Command for Command with fn help(self) {
  match self {
    Doctor =>
      @help.CommandHelp::new(
        "doctor",
        group=by_the_agent,
        text=(
          #|Says whether the product at `--dir` (`.` when not given) can be run by `trot-cli`, each missing piece with its fix: reads everything, changes nothing.
          #|
          #|It reads, on this machine: the ledger under `qa/` (each rule a single file keeps); `qa/up.sh`, which must be there and executable; and, when a flow of that engine exists, the npm packages the engine needs, pinned to one exact version in the product's package.json and installed at it in its node_modules. trot-cli carries no Node of its own: the product's node_modules hold its Playwright and Appium. For an iOS flow also `simhangar`, whose simulators it runs on, and WebDriverAgent built for this Xcode (`trot-cli ios --help`). A scene flow needs nothing more: no simulator, Appium or WebDriverAgent; one bound to a target needs the product's `moonlight-protocol` of the profile {const:binding_profile} or later ({const:compatibility_profile} for one that accepts compatibility mode), and its host is checked by each run, not here (`trot-cli explore --help`). The engines and their packages:
          #|
          #|{table:engine}
          #|
          #|Answers `{"findings": [{"finding": "…", "fix": "…"}]}`, empty when there is nothing to fix, exit 0 whatever it finds.
        ),
      )
    Check =>
      @help.CommandHelp::new(
        "check",
        group=by_the_agent,
        text=(
          #|Checks the whole ledger, for the product's gate to run: every file in its shape, and the rules between files. Reads the ledger under `qa/` at `--dir` (`.` when not given) and each flow's script, writes nothing. It reads `lightbox.flows.json` too, which must be what `trot-cli lightbox flows` writes.
          #|
          #|A ledger that keeps every rule answers `{"checked": {"flows": 2, "findings": 5, "decisions": 1}}`, exit 0. One that breaks a rule answers it as a refusal, `{"error": "…", "faults": [{"code": "<rule>", "message": "`<file>` …", "fix": "…"}]}`, every rule broken at once, each message opening with the file, exit {const:ledger_exit}. The rules:
          #|
          #|{table:rule}
          #|
          #|A script names a finding as `[finding:<id>]`, best in the title of the test that asserts it: `test('[finding:cart-total] the total follows the quantity', …)`; and pictures a step of the flow as `[step:<name>]` (`trot-cli explore --help`).
          #|
          #|`check --open` also names each defect that has not ended, `open_defect`: run it as the last step of an issue, so no defect is left neither fixed, filed nor withdrawn (`trot-cli fix --help`). A product's gate may run it too.
        ),
        args=[
          @help.Arg::flag(
            "open",
            help="Also name each defect neither fixed, filed nor withdrawn.",
          ),
        ],
      )
    Flow =>
      @help.CommandHelp::new(
        "flow",
        group=by_the_agent,
        text=(
            #|Lists the ledger's flows, shows one whole, or imports them from lightbox's flow file.
            #|
            #|`flow list` answers `{"flows": [<flow>, …]}`, each as its `flow.json` holds it, sorted by name. `flow show <flow>` answers `{"flow": <flow>, "findings": [<finding>, …], "decisions": [<decision>, …], "replay": <its last replay's record, or null>, "trial": <the trial its script passed, or null>}`; a flow the ledger has not is refused `no_flow`, exit 4.
            #|
            #|`flow import lightbox.flows.json` is run once per product, for one whose flow file was written by hand: it defines each flow of the file, in its order, as `qa/flows/<flow>/flow.json`, and answers them as `flow list` does. A flow's `title` is its name in the file, and its name that title in lowercase, the letters a-z and digits of it, `-` between its words, or `flow-<n>`, its place in the file, when that leaves nothing or an earlier flow's name; its engine is `--engine`, and it has no script until it is explored (`explore begin --flow <flow> --script <path>`): `check` takes it so, and `replay` leaves it out. The path is from the repository's root. The file's `language`, when it has one, becomes the ledger's. A file that is not lightbox's flow file, or is in another language than the flows the ledger has, is refused `bad_flows`, exit 2, and one with a flow the ledger has, `flow_exists`, exit 7; neither writes anything. Then run `trot-cli lightbox flows`: from then on the file is generated.
            #|
            #|`list` and `show`:
            #|
          ) +
          reads_ledger,
        args=[
          @help.Arg::positional("verb", help="What to do.", values=[
            ("list", "Every flow's definition."),
            ("show", "One flow, its findings and its decisions."),
            ("import", "Define the flows of a hand-written flow file."),
          ]),
          @help.Arg::positional(
            "flow",
            help="`show`: the flow's name; `import`: the file's path.",
            required=false,
          ),
          @help.Arg::option(
            "engine",
            help="`import`: what will drive the flows' scripts; `playwright` when not given.",
            value_name="ENGINE",
            values=values(@ledger.Engine::all()),
          ),
        ],
      )
    Explore =>
      @help.CommandHelp::new(
        "explore",
        group=by_the_agent,
        text=(
          #|Explores a flow and records it: `begin` defines the flow, `done` tries its script and lets it be replayed; `record` writes a scene flow's script from what Moonlight recorded, and from a recording defines the flow too.
          #|
          #|You drive the product yourself (for the web, the Playwright CLI against `qa/up.sh <port>`; for iOS, `trot-cli ios --help`, which also says how its script differs, and how many simulators `done` and `review` take and how to hold a slot for each; for a scene flow, Moonlight on the app's provider, then `explore record`, below); trot-cli holds what you record to its rules. The order:
          #|
          #|1. `explore begin --flow checkout --title "Check out" --description "A shopper buys what is in the cart" --script e2e/checkout.spec.ts --steps "cart: two items | Open the cart | Each item with its price, and the total"` writes the flow's `flow.json`. A new flow takes all four. Write the title, the description and each step's name and description in the first language of `lightbox languages`; `lightbox help flows` says the rest, and how to work a product's flows out. On a flow the ledger has, each option given replaces that field, and none changes nothing. `--order 3` places the flow third in lightbox's list, new or not: the flows from there on move one down, every flow is numbered by its place, and each whose `order` changed is written. It answers the flow as `flow show` does: its findings to reconcile, its last replay.
          #|2. Register what you see with `trot-cli finding add`: each defect, each baseline worth keeping, each suggestion.
          #|3. Write the script: each defect and baseline asserted with `expect`, imported from `@playwright/test`, in a test whose title names it as `[finding:<id>]`. Assert what should hold: a defect's test fails until the defect is fixed. One finding per test is best, the defect's `expect` last: an `expect` after one that fails is not reached, so not tried. Where the script is at a step of the flow, picture it: `await test.info().attach('[step:Open the cart]', { body: await page.screenshot(), contentType: 'image/png' });`. Name every step so, its name written as it is (double quotes around one with an `'`, never `\'`); of several pictures of a step, the first counts.
          #|4. `trot-cli lightbox flows` writes the flow list for lightbox, `--language <tag>` the first time.
          #|5. `explore done --flow checkout` tries the script; commit the script, `qa/` and `lightbox.flows.json` when it passes, then `trot-cli replay` runs it.
          #|
          #|## The trial run
          #|
          #|`done` runs the script as `replay` does, on the tree as it is, committed or not: once plain, then once more for each assertion of the test that has the most, the n-th run inverting the n-th assertion of every test (once it held, its opposite is asserted), the product started anew for each run. The runs go one after another; a web or scene flow's inverted ones go beside each other where `qa/up.sh` says it may run several times at once (`trot-cli help ledger`). An assertion is one `expect` in the source, however often it runs. The trial passes when the flow walks; each defect not `fixed` is red and every other finding green; every defect and baseline not withdrawn is asserted; every assertion is in a test naming one; and every assertion failed its test once, plain or inverted.
          #|
          #|It then writes `qa/flows/<flow>/trial.json`, the fingerprint of the script as tried, and answers `{"trial": <the plain run, as `replay` answers a flow>}`. A script of another fingerprint is refused by `replay` and `check` as `untried` until `done` passes again; what the script imports is not in the fingerprint. A trial that does not pass is refused, exit 9, every fault at once (`trial_failed`, `not_asserted`, `assertion_unnamed`, `never_red`), and writes nothing. Before it runs, `done` refuses a ledger that breaks another rule of `check` (exit {const:ledger_exit}), `no_flow` and `no_script`. Logs and reports go under `~/.cache/trot-cli/trials/`.
          #|
          #|## A scene flow
          #|
          #|A scene flow (`--engine scene`) is explored in Moonlight, on the provider that serves the app's scenes (the Moonlight Protocol's WebDriver profile), and recorded there as a trace: JSON lines, each `moonlight:scene.action` event as BiDi sent it and, after the last, an Inspect of the scene as its Classic response; other lines are skipped. In place of step 3, `explore record --flow sign-in --trace <path> --finding signed-in` writes the flow's script from it: the trace's scenario and variant selected; each input sent to the control of its semantic ID, found anew for each, so a press recorded at a point goes to the control it hit, wherever that is now; then one assertion per control the inputs changed, of its value and traits as the inspection saw them. It pictures the flow's last step after the last input and, with more than one step, its first once the scenario is selected. Its test names `--finding`, registered before with `finding add`, a baseline as a rule.
          #|
          #|The text of an input the provider redacted, or into a control it marks secure, is in no trace and never written: give the fixture's own, `--substitute secret=<text>`, never a real one. `--session` names the provider session of a trace that holds several. A trace that names no session to record, holds no inspection after its last action, an action without a semantic ID, a semantic ID two controls carry, or a sensitive input without a substitute, and a substitute for no sensitive input, are refused `bad_trace`, exit 2; a flow not of `scene`, `not_scene`, exit 6; neither writes anything. It answers `{"recorded": {"flow": "sign-in", "script": "e2e/sign-in.spec.ts", "session": "s6", "inputs": 3, "expects": ["name", "status", "submit"]}}`. The script imports the profile's extension commands from the product's `moonlight-protocol`: record it again rather than edit it. Then go on at step 4.
          #|
          #|A Moonlight live session hands its actions out as a recording, `GET /live/<id>/recording`: `{"kind": "moonlight.recording", "version": 1, "scenario": …, "variant": {…}, "actions": [<the profile's ActionRecord>, …]}`. In place of steps 1 to 3, `explore record --flow sign-in --recording <path> --finding as-recorded --title "Sign in" --description "A user signs in" --script e2e/sign-in.spec.ts --substitute secret=<text>` defines the flow from it, `--recording -` reading it from stdin: its `flow.json`, engine `scene`, one step per action, named by its place, kind and control (`2. type secret`), described by the outcome Moonlight recorded (`Changes secret; secret focused`), its screen the scenario; the finding `--finding` as a baseline, when the flow has none of that id; and the script, which selects the scenario in the first variant the session lists of it in the recorded locale and appearance, whatever its size and, unless several fit, its `id` (so one script serves the flows of every target; the `id`: "A scene flow bound to a target" below), then for each step inspects the scene, does the action to the control of its semantic ID, pictures the step and expects its outcome: the controls whose value or traits changed, the one typed into among them, and the one focused. A flow of the ledger is recorded again so, its steps rewritten and what is not given kept; a new one takes `--title`, `--description` and `--script`. Write them in the ledger's language; the steps' names and descriptions are trot-cli's. `--substitute` is as for a trace: a redacted action's text is in no recording, and the ledger never holds the fixture's own. Refused as for a trace, `bad_trace` naming what the recording lacks (an action, a semantic ID of each, one scenario and variant, a substitute for each redacted input), `not_scene` for a flow of another engine, a new flow without the three `usage`; nothing is written. It answers the flow as `flow show` does. Then go on at step 4.
          #|
          #|A scene script takes `driver`, WebdriverIO attached to a provider session trot-cli opened for the run, as an iOS one does (`trot-cli ios --help`), and runs on no simulator. It holds after the rows reorder or the locale changes, its controls found by semantic ID; at a control gone, or carried by two now, the flow is cut off, the message naming the ID. Then record it again.
          #|
          #|## A scene flow bound to a target
          #|
          #|An app made for iOS is replayed on an iPhone, for iPadOS on an iPad, for macOS on a Mac, at every stage: `--target <platform>/<device family>` (`ios/iphone`, `ipados/ipad`, `macos/mac`) on `begin` or `record --recording` binds a scene flow to one, kept in its `flow.json` as `target`. Each run of it asks the provider for a session bound to that target (the profile {const:binding_profile} or later) and holds the run to the host that serves it: the provider's runtime of that platform and device family, on device. A compatibility mode stands in only where the flow opts in: `--accept compatibility` keeps `"accept": ["device", "compatibility"]` in its `target`, and each run of it then asks for the profile {const:compatibility_profile} and takes also its platform's app in another family's compatibility mode (an iOS app on an Apple silicon Mac for `ios/iphone`); each picture of such a run keeps the environment it was drawn in, compatibility's, never shown as a device's (`trot-cli help ledger`), and `--accept device` takes the opt-in back. A provider with no such host (a Mac, a simulator or a virtual machine never stands in, opted in or not; an iOS app in its compatibility mode only where the flow opts in), one older than {const:binding_profile} ({const:compatibility_profile} for a flow that opts in), one that answers another target or host, and a host that changes during the run (a state or a picture rendered elsewhere) end the run `setup-failed`, its log saying why and what to connect; nothing is asserted, no finding gets a result and no picture is handed on, and it never falls back to another engine, host or simulator. Each picture is then the profile's Capture, judged by the product's `moonlight-protocol` (`verify`) and its digest checked. Each run starts the product for its target: `qa/up.sh <port> scene <platform>/<device family>` (`qa/up.sh <port> scene ios/iphone`), so a product whose provider serves one host starts the one that target needs, and one `replay` runs flows bound to targets on different hosts, each on its own; when you drive a bound flow yourself, start it so. Without `--target` a flow is bound to no host, its product started `qa/up.sh <port>`, and runs as before.
          #|
          #|One semantic script serves every target: a flow per target names the same `--script`, so each target's results, record and pictures are its own and a pass on one host is never another's (`trot-cli help ledger`). A flow recorded with `record --recording` into a script another flow names keeps that script's test: the recording's actions, outcomes and finding must be the script's, or it is refused `bad_trace` naming the first line that differs, nothing written; record them so, or give another `--script`. An `id` the provider gives its variants names a display, so the script selects by none where one variant fits the recorded locale and appearance. Where several fit, two text sizes of one display, it selects the one of the `id` recorded on the session's target, and ends naming the variants listed when none has it; on a target with no `id` recorded, the first. It keeps one `id` per target, so flows of one target share a script only when recorded in one variant: another `id` is refused `bad_trace`. A recording that adds or changes an `id` changes the script: run `explore done` again for each flow that names it. A recording keeps where it was rendered: one whose host changed during it is refused `bad_trace`; without `--target`, and for a flow that names none, the recording's own target binds the flow when it was rendered on a host of it, and one recorded for a target on a host that does not serve it, an iPhone's drawn on a Mac, is refused `bad_trace` until `--target` names the target its actions are kept for.
          #|
          #|## After a cutoff
          #|
          #|A flow whose last replay ended `cutoff` no longer walks: explore it again. Go through its old findings: assert each that still stands in the new script, `finding update` what reads otherwise now, `finding withdraw` what is gone. Decide whether the product was revamped or broke, and give `done` that as `--cutoff` with your `--basis`: it is kept as the flow's decision `cutoff-<commit>`, which the owner may overrule. Without it `done` is refused `cutoff_undecided`, exit 8.
          #|
          #|Decide it yourself when you can. When you cannot go on without the owner, `explore review --flow checkout` shows them the draft: it runs the script as it is, tried or not, hands a picture of each step it reached to `lightbox review --submitter "trot-cli explore" --timeout <seconds>`, staged as `replay --lightbox` stages its pictures (`trot-cli replay --help`, "Pictures for lightbox"), and waits until the owner submits the review, `--timeout` at most. It answers `{"review": <what lightbox answered, {"feedback": […], "summaries": […]}>}`, and lightbox's line naming the page it waits on goes to stderr. What lightbox refuses, its wait timed out among it (the message names the review, which stays open: `lightbox feedback <review>` prints it once submitted), and a run that pictured no step are refused `lightbox`, exit 11. It writes nothing to the ledger.
        ),
        args=[
          @help.Arg::positional("verb", help="What to do.", values=[
            ("begin", "Define a new flow, or begin on one again."),
            ("done", "Try the flow's script, and record that it passed."),
            ("review", "Show the owner the draft's pictures, and wait."),
            (
              "record", "Write a scene flow's script from a Moonlight trace, or define the flow and its script from a recording.",
            ),
          ]),
          @help.Arg::option(
            "flow",
            help="The flow, by name; always given.",
            value_name="FLOW",
          ),
          @help.Arg::option(
            "title",
            help="`begin`: the flow's name in the product's own words, one line, as lightbox shows it.",
            value_name="TEXT",
          ),
          @help.Arg::option(
            "description",
            help="`begin`: what the user does in the flow, one line.",
            value_name="TEXT",
          ),
          @help.Arg::option(
            "engine",
            help="`begin`: what drives the script; `playwright` for a new flow when not given.",
            value_name="ENGINE",
            values=values(@ledger.Engine::all()),
          ),
          @help.Arg::option(
            "target",
            help="`begin`, `record --recording`: the platform and device family a scene flow is replayed for, `<platform>/<device family>` (`ios/iphone`, `ipados/ipad`, `macos/mac`): each run then only on a host of that target. Kept when not given; from a recording, its own when it was rendered on such a host.",
            value_name="TARGET",
          ),
          @help.Arg::option(
            "accept",
            help="`begin`, `record --recording`: the environments a scene flow's target accepts. `compatibility` lets its platform's app in another family's compatibility mode (an iOS app on an Apple silicon Mac) stand in for its device, each picture of it kept as compatibility's, never a device's; `device`, its device alone, as without it. Kept when not given; the flow must be bound to a target.",
            value_name="ENVIRONMENTS",
            values=[
              ("device", "Its device alone."),
              (
                "compatibility", "Its device, or its platform in compatibility mode.",
              ),
            ],
          ),
          @help.Arg::option(
            "needs",
            help="`begin`: the features an iOS flow's simulator needs turned on, comma-separated, by simhangar's names (`simhangar help needs`): `photos` for one that opens the photo picker. `none` takes them back; kept when not given.",
            value_name="FEATURES",
          ),
          @help.Arg::option(
            "script",
            help="`begin`: the script's path from the repository's root, written or not yet.",
            value_name="PATH",
          ),
          @help.Arg::option(
            "steps",
            help="`begin`: the flow's steps, one per line, each `<screen>: <state> | <name> | <description>`: the screen and its state as the product's render tests name them for lightbox, the step's name and one line on it.",
            value_name="STEPS",
          ),
          @help.Arg::option(
            "order",
            help="`begin`: the flow's place in lightbox's list, from 1; the flows from there on move one down. A new flow without it comes after those with one.",
            value_name="N",
          ),
          @help.Arg::option(
            "cutoff",
            help="`done`: why the flow's last replay was cut off.",
            value_name="CAUSE",
            values=values(@core.Cause::all()),
          ),
          @help.Arg::option(
            "basis",
            help="`done`: what `--cutoff` is decided by, such as the commit that redesigned the screen.",
            value_name="TEXT",
          ),
          @help.Arg::option(
            "timeout",
            help="`review`: how long to wait for the owner, such as `90s`, `30m` or `2h`; `30m` when not given.",
            value_name="TIME",
          ),
          @help.Arg::option(
            "trace",
            help="`record`: the Moonlight trace, JSON lines, its path from the repository's root unless absolute.",
            value_name="PATH",
          ),
          @help.Arg::option(
            "recording",
            help="`record`: Moonlight's recording of a live session, `{\"kind\": \"moonlight.recording\", …}`, its path from the repository's root unless absolute, or `-` for stdin; in place of `--trace`.",
            value_name="PATH",
          ),
          @help.Arg::option(
            "finding",
            help="`record`: the flow's finding the recorded expectations assert, a baseline as a rule; from a recording, registered as a baseline when the flow has none of that id.",
            value_name="ID",
          ),
          @help.Arg::option(
            "session",
            help="`record`: the provider session of the trace to record, when it holds actions of several.",
            value_name="ID",
          ),
          @help.Arg::option(
            "substitute",
            help="`record`: `<semantic-id>=<text>`, the fixture's own text typed into that control for an input the trace redacted; once per such control.",
            value_name="ID=TEXT",
            repeatable=true,
          ),
          up_timeout_arg,
        ],
      )
    Finding =>
      @help.CommandHelp::new(
        "finding",
        group=by_the_agent,
        text=(
          #|Registers, changes, withdraws and lists the findings of the ledger's flows.
          #|
          #|`finding add cart-total --flow checkout --kind defect --severity P2 --should-hold "The total follows the quantity" --seen "It stays at one item's price" --repro $'add two items\nopen the cart'` registers one, `open` from today; every kind takes `--should-hold`, `--seen` and `--repro`, and a defect `--severity`. `finding update <id> --flow <flow>` replaces each field given; a finding's kind stays: withdraw it and add another. `finding withdraw <id> --flow <flow> --why "<reason>"` ends it, its reason kept. Each writes `qa/flows/<flow>/findings/<id>.json` and answers the finding as it is, `{"flow": "<flow>", "finding": <finding>}`; done again, it changes nothing. A defect or baseline is then asserted by the flow's script, and the script tried (`trot-cli explore --help`).
          #|
          #|`finding list` answers `{"findings": [{"flow": "<flow>", "finding": <finding>}, …]}`, by flow, then by id; its status is its `history`'s last. `--flow`, `--kind` and `--open` narrow it: `finding list --kind suggestion --open` are the suggestions not yet decided.
          #|
          #|Refused: a flow the ledger has not (`no_flow`) or an id the flow has not (`no_finding`), exit 4; `add` of an id that says something else (`finding_exists`), exit 7; a field missing or not its shape (`usage`), exit 2; and a ledger whose files do not read, exit {const:ledger_exit}. The file shapes are `trot-cli help ledger`.
        ),
        args=[
          @help.Arg::positional("verb", help="What to do.", values=[
            ("list", "The findings, each with its flow."),
            ("add", "Register a finding."),
            ("update", "Change what a finding says."),
            ("withdraw", "End a finding that is none after all."),
          ]),
          @help.Arg::positional(
            "finding",
            help="The finding's id, for every verb but `list`.",
            required=false,
          ),
          @help.Arg::option(
            "flow",
            help="The finding's flow; for `list`, only this flow's findings.",
            value_name="FLOW",
          ),
          @help.Arg::option(
            "kind",
            help="`add`: what it is; `list`: only this kind.",
            value_name="KIND",
            values=values(@ledger.Kind::all()),
          ),
          @help.Arg::flag("open", help="`list`: only those still `open`."),
          @help.Arg::option(
            "severity",
            help="`add`, `update`: how bad a defect is.",
            value_name="SEVERITY",
            values=values(@ledger.Severity::all()),
          ),
          @help.Arg::option(
            "should-hold",
            help="`add`, `update`: what should hold.",
            value_name="TEXT",
          ),
          @help.Arg::option(
            "seen",
            help="`add`, `update`: what was seen.",
            value_name="TEXT",
          ),
          @help.Arg::option(
            "repro",
            help="`add`, `update`: the steps that make it seen again, one per line.",
            value_name="STEPS",
          ),
          @help.Arg::option(
            "why",
            help="`withdraw`: the reason.",
            value_name="TEXT",
          ),
        ],
      )
    Fix =>
      @help.CommandHelp::new(
        "fix",
        group=by_the_agent,
        text=(
          #|Ends a defect: `done` when this branch fixed it, `filed` when it is outside the issue's scope. The third end is `trot-cli finding withdraw`, for a defect that is none after all. `trot-cli check --open` names each defect with none of the three.
          #|
          #|`fix done cart-total --flow checkout` proves the fix by a red, then a green: a replay recorded the defect failed on a commit before this one (the flow's replay record keeps the last commit that saw each finding red), and the replay `fix done` runs now, of the flow alone, on this commit, sees it pass. The order: `trot-cli replay --flow checkout` while the defect is there; fix it, keeping its test as it is; commit; `fix done`. It replays as `replay` does, and refuses what `replay` refuses (exit {const:ledger_exit}, 4, 5, 6). Refused: no red recorded, or the red's commit is not an ancestor of this one (`no_red`), the red recorded on this commit or the replay not seeing it pass (`still_red`), exit 10; a finding that is no defect, or withdrawn (`not_open`), exit 7. It writes the flow's replay record whenever it ran, and on a green the finding's `fixed` change; it answers `{"flow": "checkout", "finding": <finding>, "replay": <the replay, as `replay` answers a flow>}`. A defect `fixed` already is answered as `finding` answers it, and nothing is run. Commit what it wrote.
          #|
          #|`fix filed cart-total --flow checkout --issue <checkout>#<n>` ends a defect this issue does not fix: its `filed` change carries the issue, and it answers `{"flow": "checkout", "finding": <finding>}`. The defect stays asserted by its script, red; a later `replay` that sees it green writes its `fixed` change. Filed again under another issue, it gets another change; under the same, nothing. A fixed or withdrawn defect, or a finding that is no defect, is refused `not_open`, exit 7.
        ),
        args=[
          @help.Arg::positional("verb", help="What to do.", values=[
            (
              "done", "Prove a defect fixed on this branch: red before, green now.",
            ),
            ("filed", "Record the issue a defect was filed as."),
          ]),
          @help.Arg::positional("finding", help="The defect's id."),
          @help.Arg::option(
            "flow",
            help="The defect's flow; always given.",
            value_name="FLOW",
          ),
          @help.Arg::option(
            "issue",
            help="`filed`: the issue, `<checkout>#<n>`.",
            value_name="ISSUE",
          ),
          up_timeout_arg,
        ],
      )
    Replay =>
      @help.CommandHelp::new(
        "replay",
        group=by_the_agent,
        text=(
          #|Replays flows against the product, as it is at the repository's commit: run it before a release, and to see a defect red before its fix and green after.
          #|
          #|It refuses a ledger that breaks a rule `check` names (exit {const:ledger_exit}), a script that did not pass its trial run or was changed since (`untried`) among them, a flow the ledger has not (`no_flow`), one without a script (`no_script`), and a repository with changes not committed or no commit (`not_committed`): a replay is of a commit. Then, for each flow, it picks a free port, runs `qa/up.sh <port>` in a process group of its own, waits until http://127.0.0.1:<port> answers (`--up-timeout` seconds at most), runs the flow's script with the product's own Playwright (`node_modules/.bin/playwright`) and a config of trot-cli's own (the repository its test directory, the base URL the product, a JSON report; the product's `playwright.config` is not read), and stops the whole process group, also on an error or an interrupt. So each flow runs on a product of its own, started anew, as its trial did, one flow after another, or web and scene flows beside each other where `qa/up.sh` says it may run several times at once (`trot-cli help ledger`): flows of one replay share the repository's commit and nothing else, and what one flow changes in the product no other sees. An iOS flow's product is started with `qa/up.sh <port> ios <udid>` on a simulator leased for it and given back after, also on an error or an interrupt (`trot-cli ios --help`, which says how many simulators a run takes and how to hold a slot for each). A scene flow's product is the provider `qa/up.sh <port>` starts: once it answers, trot-cli checks that its Status serves the Moonlight Protocol's WebDriver profile {const:profile_major}, opens a provider session on it, hands that to the script as `driver`, and deletes it before it stops the group, also on an error or an interrupt; a provider that does not answer, or not on the profile, ends the run `setup-failed`, its log naming why, and never on a simulator. A flow bound to a target starts its product with `qa/up.sh <port> scene <platform>/<device family>` and opens its session bound to it, on a host of that target alone, and is held to that host until it ends (`trot-cli explore --help`). Each flow's logs, config and report go under `~/.cache/trot-cli/replays/`.
          #|
          #|Answers `{"commit": "<sha>", "replays": [{"flow": "checkout", "target": null, "runtime": null, "verdict": "red", "findings": [{"id": "cart-total", "type": "defect", "result": "failed", "since_last": "regressed", "expected": "\"$20\"", "actual": "\"$10\"", "message": "Error: expect(locator).toHaveText(expected) failed"}], "failures": [], "cutoff": null, "log": null, "script_ms": 1840, "up_ms": 2310}], "lightbox": null}`, exit 0 whatever the verdicts: red is a result. `failures` are the failed assertions of tests that name no finding, `{"test", "message"}`; `cutoff` the action that failed, `{"test", "message"}`; `log` the tail of the log that says why for `setup-failed`. `target` is the flow's, `{"platform", "deviceFamily"}`, for a scene flow bound to one, and `runtime` the host its provider session ran on, `{"platform", "deviceFamily", "environment", "osVersion"}`, as the provider observed it, `null` for a run that reached none; a bound run is held to that host throughout (`trot-cli explore --help`). `script_ms` is how long the flow's script took, in milliseconds: the sum of its tests' `duration` in Playwright's report, `null` when no test ran. `up_ms` is how long the product took to come up, in milliseconds: from starting `qa/up.sh` (an iOS flow's lease of its simulator first) until it answered, `null` when it did not. The two times are the answer's alone: the replay record keeps neither, so two replays of one commit write the same record. A verdict is one of:
          #|
          #|{table:verdict}
          #|
          #|Each defect or baseline not withdrawn is a finding of the flow's answer, asserted by the tests whose title names it as `[finding:<id>]`; its `result` is `null` when no test asserted it (cut off, skipped), else one of:
          #|
          #|{table:result}
          #|
          #|and `since_last` compares it with its last recorded result:
          #|
          #|{table:since_last}
          #|
          #|It writes each flow's replay record, `qa/flows/<flow>/replay.json` (`trot-cli help ledger`): its verdict, the commit, each finding's last result and the last commit that saw it red. Commit it with the change it judged; it is the one change a replay leaves that does not refuse the next. A `filed` defect it sees pass gets its `fixed` change written too (`trot-cli fix --help`): commit that before the next replay.
          #|
          #|## Pictures for lightbox
          #|
          #|`replay --lightbox` ends with `lightbox add --submitter "trot-cli replay"` of one picture per step: the first its script attached as `[step:<name>]`, with a manifest naming the step's screen and state. They wait in `.trot-cli/lightbox/<flow>/<screen>-<state>.png`, the path lightbox knows each by, and are removed once handed over. `lightbox` in the answer is then `{"batch": 12, "pictures": [{"flow": "checkout", "step": "Open the cart", "path": "…", "version": 3, "outcome": "changed"}], "missing": [{"flow": "checkout", "step": "Pay"}]}`, `missing` the steps the replay did not reach, `batch` null when it reached none; each flow's replay record keeps its steps' paths and versions, never a picture. It is refused before it runs while `lightbox.flows.json` is not what `trot-cli lightbox flows` writes (`flows_file`). When lightbox does not take the pictures it is refused `lightbox`, exit 11, the replay records written all the same: `trot-cli flow show <flow>` has the verdict. lightbox reads its own environment (`LIGHTBOX_DB`, `LIGHTBOX_SERVER`), and the repository needs a remote `origin`.
        ),
        args=[
          @help.Arg::option(
            "flow",
            help="The flows to replay, by name, comma-separated (`checkout,search`); every flow with a script when not given.",
            value_name="FLOWS",
          ),
          @help.Arg::flag(
            "lightbox",
            help="Hand a picture of each step to lightbox.",
          ),
          up_timeout_arg,
        ],
      )
    Lightbox =>
      @help.CommandHelp::new(
        "lightbox",
        group=by_the_agent,
        text=(
          #|Writes the app's flow list for lightbox: `lightbox flows` writes `lightbox.flows.json` at the repository's root from the ledger's flows, which are the list's one home.
          #|
          #|Each flow is listed by its `title`, with its description and its steps, in the order of the flows' `order`, then by name; a flow without a script is listed too. Run it after a flow's definition changed and commit the file; never edit it: `trot-cli check` refuses one that differs from what this writes (`flows_file`). lightbox takes no field it does not know, so the file itself cannot say it is generated. A product whose file was written by hand imports it first (`trot-cli flow --help`): this overwrites it.
          #|
          #|`--language zh-Hans` says which language the flows' labels are written in, their titles and descriptions and their steps' names and descriptions: one for the whole ledger, kept in `qa/flows/labels.json` and written as the file's `language` from then on. It translates nothing: write every flow's labels in that language first (`explore begin`; which language, `lightbox help flows` says). A ledger never told one writes none.
          #|
          #|Answers the flows in the file's order, `{"flows": [<flow>, …]}`, each as its `flow.json` holds it. Refused: a ledger whose files do not read, or with a title twice (`title_twice`), exit {const:ledger_exit}; one without flows (`no_flow`), exit 4. The pictures go with `trot-cli replay --lightbox`.
        ),
        args=[
          @help.Arg::positional("verb", help="What to do.", values=[
            ("flows", "Write `lightbox.flows.json`."),
          ]),
          @help.Arg::option(
            "language",
            help="The tag of the language the flows' labels are written in, such as `zh-Hans`; the one the ledger keeps when not given.",
            value_name="TAG",
          ),
        ],
      )
    Ios =>
      @help.CommandHelp::new(
        "ios",
        group=by_the_agent,
        text=(
          #|Drives the product's iOS app for the agent exploring it, on the same Appium session a replayed script gets: `session start`, look with `screen`, act with WebdriverIO, `session stop`.
          #|
          #|An iOS flow (`--engine appium`) is explored, tried and replayed by the commands a web flow is (`trot-cli explore --help`). It runs on the product's own Appium 3, XCUITest driver and WebdriverIO, in its node_modules, and on a simulator leased from simhangar's pool (`simhangar --help`), trimmed of system services: what a flow needs of them, it names (below). trot-cli boots none, and keeps simhangar's answers to a run's lease and release in that run's `simhangar.log`, beside its other logs. Several worktrees run at once, each on its own simulator, ports and copy of WebDriverAgent.
          #|
          #|## What a flow needs of its simulator
          #|
          #|A feature the trim turns off does not answer until the lease names it. Appium, WebDriverAgent and most apps need none; an app that opens the system photo picker needs `photos`, without which the picker's grid stays empty and the flow is cut off. The names are simhangar's (`simhangar help needs`). A flow's are kept in its `flow.json` as `needs`, and nowhere else: `trot-cli explore begin --flow <flow> --needs photos,push` sets them, `--needs none` takes them back. Every lease of the flow (`replay`, `fix done`, `explore done`, `explore review`) turns them on, and `ios session start` those of all the ledger's iOS flows: name a new flow's before it, and stop and start a session that runs. The run's `simhangar.log` lists them under `needs`. A name simhangar does not know ends the run `setup-failed`, a session `ios_failed`, with simhangar's own refusal.
          #|
          #|## How many simulators a run takes
          #|
          #|One for each iOS command that runs, while it runs: `replay`, `fix done`, `explore done` and `explore review` of an iOS flow each lease one, its flows one after another; an open `ios session` keeps one until `ios session stop`. They add up: a replay beside an open session is two, three replays at once three. A simulator's first boot starts over 200 processes at once, and two boots that overlap overload a host; so a host that counts its simulators gives each a slot, and commands run at once hold a slot each.
          #|
          #|On a host factorium runs, a worker holds the slot of each command with `factorium worker exclusive --resource host --resource simhangar -- trot-cli replay`, and of a session with `factorium worker hold simhangar --for <time>` before `session start`, `factorium worker release simhangar` after `session stop`. A command run inside that hold takes no slot of its own: stop the session before it, as below. A product's `[cut]` step, which replays every flow before a release, holds its slot with `factorium heavy run --resource simhangar -- trot-cli replay`: the cut holds the host already, so the step asks for the simulator alone. trot-cli itself holds nothing: it runs on hosts without factorium.
          #|
          #|## Before the first run
          #|
          #|`ios wda` builds WebDriverAgent, the runner Appium drives the app through, for the driver the product pins and this Xcode, under `~/.cache/trot-cli/wda/`, about a minute, and answers `{"wda": "<path>", "built": true}`, `built` false when it was there. Nothing else builds it: until it is there, a run is `setup-failed` and `trot-cli doctor` names it.
          #|
          #|`qa/up.sh <port> ios <udid>` is how an iOS flow's product starts: it starts the local server on 127.0.0.1 at the port, installs the app on the booted simulator `<udid>` and launches it against that server (`xcrun simctl install <udid> <app>`, `xcrun simctl launch <udid> <bundle id> …`), and runs until it is stopped. The product is up once the port answers and its app is in front, within `--up-timeout` seconds, its build among them.
          #|
          #|## Exploring
          #|
          #|`ios session start` leases the simulator, starts the session and the product, and answers `{"session": {"id": "…", "udid": "…", "product_port": 50123, …}, "attach": {…}}`; run again, it answers the session that runs. A repository has one. It keeps its simulator until `ios session stop`, which gives everything back and answers the session it stopped (`null` for none); a forgotten one ends after {const:session_hours} hours. Stop it before a replay: a replay takes a simulator of its own.
          #|
          #|`ios screen` answers what is on the screen: `{"screen": {"app": "<bundle id>", "picture": "<path>.jpg", "elements": [{"n": 3, "kind": "Button", "id": "add", "label": "Add", "rect": {"x": 180, "y": 420, "width": 40, "height": 22}, "find": "~add"}]}}`. The elements are the visible ones that say something or are acted on, `inside` the number of the one around it, each boxed under its number `n` in the picture. `find` is the selector that finds that element alone: its accessibility id (`~add`), else its kind and label (`-ios predicate string:…`). An element neither tells from another has no `find` but `tap`, the point of its middle: a last resort, for it breaks when the layout moves; giving the element an accessibility id in the app is better.
          #|
          #|Act with the product's WebdriverIO, from its repository, `attach` as `session start` answered it: `node --input-type=module -e 'import { attach } from "webdriverio"; const driver = await attach(<attach>); await driver.$("~add").click();'`. For a `tap`: `await driver.execute("mobile: tap", { x: 200, y: 431 })`.
          #|
          #|## The script
          #|
          #|It is a Playwright Test `.spec.ts`, as a web flow's is, whose tests take `driver`, WebdriverIO attached to the run's session, in place of `page`: `test('[finding:add-counts] a mug is counted', async ({ driver }) => { await driver.$('~add').click(); await expect.poll(() => driver.$('~count').getText()).toBe('1'); });`. Use the selectors `screen` answered. `expect` is Playwright's; `expect.poll` waits for the app. Picture a step with `await test.info().attach('[step:Add a mug]', { body: Buffer.from(await driver.takeScreenshot(), 'base64'), contentType: 'image/png' });`.
          #|
          #|Each flow's script gets a simulator and the app to itself, but its tests share them, in order: a test starts where the one before left the app.
          #|
          #|Refused: `screen` without a session (`no_session`), and a simulator, Appium, WebDriverAgent or app that did not do its part (`ios_failed`), exit 12. Logs go under `~/.cache/trot-cli/sessions/`.
        ),
        args=[
          @help.Arg::positional("verb", help="What to do.", values=[
            ("session", "Start or stop the product's session."),
            ("screen", "What is on the screen, as elements and a picture."),
            ("wda", "Build WebDriverAgent, unless it is built."),
          ]),
          @help.Arg::positional(
            "action",
            help="`session`: what to do with it.",
            required=false,
            values=[
              ("start", "Start it, or answer the one that runs."),
              ("stop", "Stop it, and give its simulator back."),
            ],
          ),
          @help.Arg::option(
            "quality",
            help="`screen`: how large the picture is; `low` when not given.",
            value_name="QUALITY",
            values=values(@core.Quality::all()),
          ),
          up_timeout_arg,
        ],
      )
    Help =>
      @help.CommandHelp::new(
        "help",
        group=by_the_agent,
        text="Shows one topic of this manual, or all of it.",
        args=[
          @help.Arg::positional(
            "topic",
            help="The topic, or `all` for the whole manual; none answers the index.",
            required=false,
          ),
        ],
      )
  }
}

///|
/// The topic of the ledger's files.
let ledger_topic : @help.Topic = @help.Topic::new(
  "ledger",
  (
    #|The ledger is the product's flows, findings and decisions, kept as JSON in its repository under `qa/` and committed with its code.
    #|
    #|## Where each file is
    #|
    #|- `qa/flows/<flow>/flow.json`: a flow's definition, one directory per flow, named as the flow.
    #|- `qa/flows/labels.json`: the language the flows' labels are written in, written by `lightbox flows --language` and `flow import`; absent until one says it.
    #|- `qa/flows/<flow>/findings/<id>.json`: one finding of the flow, its file named by its `id`.
    #|- `qa/flows/<flow>/decisions/<id>.json`: one decision taken for the flow, its file named by its `id`.
    #|- `qa/flows/<flow>/replay.json`: the flow's last replay, written by `replay`.
    #|- `qa/flows/<flow>/trial.json`: which script passed its trial run, written by `explore done`.
    #|- `qa/up.sh`: starts the product, `qa/up.sh <port>`, listening on 127.0.0.1 at that port until stopped; for an iOS flow `qa/up.sh <port> ios <udid>` (`trot-cli ios --help`); for a scene flow the app's provider of the Moonlight Protocol's WebDriver profile {const:profile_major}, `qa/up.sh <port>`, and for one bound to a target `qa/up.sh <port> scene <platform>/<device family>` (`scene ios/iphone`), a provider that serves a host of that target, so a product whose provider serves one host starts the one each flow needs (`trot-cli explore --help`).
    #|
    #|## An up script that may run several times at once
    #|
    #|A product whose `qa/up.sh` may run several times at once says so in that script, by a line that reads exactly `{const:several_line}`. Then `explore done` runs a web or scene flow's inverted runs, and `replay` its web and scene flows, beside each other, {const:runs_at_once} at most, each on a start of the product of its own; what they answer and record is the same, in the same order. Without the line, and for iOS flows always, runs go one after another.
    #|
    #|Write the line only when each start listens on its own port alone and shares no state that a flow changes: a database, a directory or a second, fixed port that two starts share fails trials at random. What a start builds is shared too: a build tool may put a new file in place with nothing to build (`cargo build` does), under a product that runs from it or watches it. Then let each start run a copy of its own, made under a lock with the build.
    #|
    #|## What is kept elsewhere
    #|
    #|Screenshots are never in the ledger: lightbox holds them. Run artifacts (logs) go under `~/.cache/trot-cli/`. A name or an id is lowercase letters, digits and `-`, a letter or digit first.
    #|
    #|`explore begin` writes a flow's definition, its `order` and the others' it moves (`--order`), and `finding` its findings; `fix` ends a defect; `explore done` writes the decision after a cutoff.
    #|
    #|## Their shapes
    #|
    #|Every file opens with its `kind`, `trot-cli.flow`, `trot-cli.finding`, `trot-cli.decision`, `trot-cli.replay`, `trot-cli.trial` or `trot-cli.labels`, and the format's `version`, {const:format_version}. A field it does not know, a field missing, empty or of the wrong type is refused, never ignored.
    #|
    #|A flow: `{"kind": "trot-cli.flow", "version": 1, "name": "checkout", "title": "Check out", "description": "A shopper buys what is in the cart", "order": 1, "engine": "playwright", "script": "e2e/checkout.spec.ts", "steps": [{"name": "Open the cart", "description": "Each item with its price, and the total", "screen": "cart", "state": "two items"}]}`. `title`, `description` and a step's fields are one line each. `title` is the flow's name in the product's words, no other flow's; `order` its place in lightbox's list, from 1, `null` or left out to come after those with one, by name; `explore begin --order` sets it, moving the others. `script`, from the repository's root, replays the flow, `null` or left out until the flow is explored. `steps` has at least one, each `name` once; its `screen` and `state` are a screen state as lightbox's manifests name it, the one a render test of that screen names too. A scene flow may name `target`, `{"platform": "ios", "deviceFamily": "iphone"}`, each lowercase as its vendor names it: it runs then only on a host of that platform and device family (`trot-cli explore --help`); with `"accept": ["device", "compatibility"]`, the only `accept` it may hold, also on its platform in another family's compatibility mode; left out, it is bound to none, and a flow of another engine names none. An iOS flow may name `needs`, `["photos"]`, the features its leased simulator turns on, by simhangar's names (`simhangar help needs`), set by `explore begin --needs`; one that opens the system photo picker needs `photos` (`trot-cli ios --help`); left out for none, and by a flow of another engine. `engine` is one of:
    #|
    #|{table:engine}
    #|
    #|The labels: `{"kind": "trot-cli.labels", "version": 1, "language": "zh-Hans"}`, `language` the tag of the one language every flow's `title` and `description` and every step's `name` and `description` are in.
    #|
    #|A finding: `{"kind": "trot-cli.finding", "version": 1, "id": "cart-total", "type": "defect", "severity": "P2", "should_hold": "The total follows the quantity", "seen": "The total stays at one item's price", "repro": ["add two items", "open the cart"], "history": [{"status": "open", "at": "2026-12-07", "issue": null, "reason": null}]}`. `type` is one of:
    #|
    #|{table:kind}
    #|
    #|`severity` is a defect's, `null` or left out for the others:
    #|
    #|{table:severity}
    #|
    #|Its `history` starts `open`, and its last change is where it stands. A status is one of:
    #|
    #|{table:status}
    #|
    #|A defect ends `fixed` (its replay red before the fix, green after: `fix done`), `filed` (its issue recorded: `fix filed`) or `withdrawn` (its reason given: `finding withdraw`); `check --open` names each that has not.
    #|
    #|A replay record, `qa/flows/<flow>/replay.json`, written by `replay` and by the replay `fix done` runs, absent until the flow's first: `{"kind": "trot-cli.replay", "version": 1, "commit": "<sha>", "verdict": "red", "findings": [{"id": "cart-total", "result": "failed", "commit": "<sha>", "red": "<sha>"}], "pictures": [{"step": "Open the cart", "path": ".trot-cli/lightbox/checkout/cart-two-items.png", "version": 3}]}`. `commit` and `verdict` are the flow's last replay's; each finding's `result` and `commit` are those of the last replay that asserted it, and `red` the commit of the last replay that saw it fail (`null` or left out when none did), kept after it passes: the red `fix done` proves a fix against. `pictures` are the path and version in lightbox of each step's last picture handed there, and for a flow bound to a target the `environment` of the runtime that drew it, `device` or `compatibility` (handed to lightbox as the variant `environment` when it is not `device`). `target` is the flow's target when it ran and `runtime` the host its provider observed, as `replay` answers them, left out when none or unknown. A record whose `target` is not the flow's now, a record from before it was bound among them, stays as it is, its provenance kept, and counts for nothing: no result, red or picture of it carries over, and the next replay on the flow's target writes the record anew. `verdict` is one of:
    #|
    #|{table:verdict}
    #|
    #|A finding's `result` is one of these, never `null`: a finding no replay has asserted is not in the record.
    #|
    #|{table:result}
    #|
    #|A program that reads the record takes how the flow stands from `verdict`, not from `findings`: a finding the last replay did not assert (cut off, skipped) keeps its earlier result, and a `red` may have no failed finding, when the failed test names none. The findings that failed on the record's commit are those whose `result` is `failed` and whose `commit` is the record's. The record is committed after its replay, so its `commit` is always before the commit that holds it: a change since under `qa/flows/` alone leaves the verdict standing; one of the product, the flow's script or `qa/up.sh` calls for a new replay.
    #|
    #|A trial, `qa/flows/<flow>/trial.json`: `{"kind": "trot-cli.trial", "version": 1, "script": "fnv1a64:<hash>"}`, the fingerprint of the script's text as it passed.
    #|
    #|A decision: `{"kind": "trot-cli.decision", "version": 1, "id": "revamp-cart", "by": "the worker of the issue, for the owner", "what": "the new cart is a revamp, not a break", "options": ["revamp: re-explore the flow", "broken: file a defect"], "chose": "revamp: re-explore the flow", "because": "the issue redesigned the cart", "undo": "file the defect, and put the old steps back"}`. The owner may overrule it.
  ),
)

///|
/// The binary's manual, assembled from the help written on each type.
fn manual() -> @help.Help[Command] {
  @help.Help::new(
    @core.binary,
    text=(
      #|`trot-cli` explores a product's flows (web through Playwright, iOS through Appium and XCUITest, an app's scenes through its provider of the Moonlight Protocol), records each as a replayable flow with its findings, and replays them before a release, for an AI agent working one issue in one git worktree. It keeps the flows, findings and decisions in the product's repository under `qa/` (`trot-cli help ledger`), and hands its screenshots and the app's flow list to lightbox: it runs `lightbox add` in `replay --lightbox` and `lightbox review` in `explore review`, and writes `lightbox.flows.json` in `lightbox flows`.
      #|
      #|Every command answers one JSON object on stdout, with `--json` or without: none answers in words yet, so a script that parses an answer passes `--json`. A refusal is `{"error": "…", "faults": [{"code": "…", "message": "…", "fix": "…"}]}`, its exit code the first fault's: 2 for `usage`, `bad_flows` and `bad_trace`, 4 for `no_flow` and `no_finding`, 5 for `not_committed`, 6 for `no_script` and `not_scene`, 7 for `finding_exists`, `flow_exists` and `not_open`, 8 for `cutoff_undecided`, 9 for a trial run that did not pass (`trial_failed`, `not_asserted`, `assertion_unnamed`, `never_red`), 10 for a fix not proved (`no_red`, `still_red`), 11 for `lightbox`, 12 for `no_session` and `ios_failed`, and {const:ledger_exit} for each rule the ledger breaks, which is also how `check` answers what it finds. Each code is one of:
      #|
      #|{table:refusal}
      #|
      #|Run `trot-cli doctor` first in a product's repository, and `trot-cli <command> --help` before a command's first run.
    ),
    args=[
      @help.Arg::option(
        "dir",
        help="The product's repository, whose `qa/` holds the ledger.",
        value_name="PATH",
        default=".",
      ),
    ],
    commands=[
      Doctor,
      Check,
      Flow,
      Explore,
      Finding,
      Fix,
      Replay,
      Lightbox,
      Ios,
      Help,
    ],
  )
  .topic(ledger_topic)
  .table("refusal", @core.Refusal::all())
  .table("rule", @ledger.Rule::all())
  .table("engine", @ledger.Engine::all())
  .table("kind", @ledger.Kind::all())
  .table("severity", @ledger.Severity::all())
  .table("status", @ledger.Status::all())
  .table("verdict", @ledger.Verdict::all())
  .table("result", @ledger.Outcome::all())
  .table("since_last", @core.SinceLast::all())
  .constant("up_timeout_default", @core.up_timeout_default)
  .constant("up_timeout_max", @core.up_timeout_max)
  .constant("session_hours", @core.session_hours)
  .constant("several_line", @core.several_line)
  .constant("runs_at_once", @core.runs_at_once)
  .constant("profile_major", @core.profile_major)
  .constant("binding_profile", @core.binding_profile)
  .constant("compatibility_profile", @core.compatibility_profile)
  .constant("ledger_exit", @core.ledger_exit)
  .constant("format_version", @ledger.format_version)
}

///|
/// Prints `answer` and exits with its code.
fn finish(answer : @core.Answer) -> Unit {
  @output.answer(ToJson::to_json(answer))
  exit(answer)
}

///|
/// Exits with `answer`'s code, once it is printed.
fn exit(answer : @core.Answer) -> Unit {
  let code = answer.exit_code().get()
  if code != 0 {
    @env.exit(code)
  }
}

///|
/// Answers `help`: the index with no topic, else the topic, `all` the whole
/// manual.
fn help(manual : @help.Help[Command], args : @argparse.Matches) -> Unit {
  let topic = value(args, "topic")
  let answer = try {
    if topic == "" {
      manual.index()
    } else {
      manual.topic_help(topic)
    }
  } catch {
    Faults(faults) => return finish(@core.Answer::usage(faults.join("; ")))
  }
  @output.markdown(answer)
}

///|
/// The value an argument was given; `None` when it was given none.
fn given(args : @argparse.Matches, name : String) -> String? {
  match value(args, name) {
    "" => None
    value => Some(value)
  }
}

///|
/// The value of `table` an argument names; the parser refused any other.
fn[T : @help.Table] coded(
  args : @argparse.Matches,
  name : String,
  table : Array[T],
) -> T? {
  given(args, name).bind(code => {
    table.iter().find_first(value => @help.Table::code(value) == code)
  })
}

///|
/// The target `--target` names, `<platform>/<device family>`; or why it is
/// none.
fn target(args : @argparse.Matches) -> Result[@ledger.Target?, String] {
  match given(args, "target") {
    None => Ok(None)
    Some(code) =>
      match @ledger.Target::parse(code) {
        Some(target) => Ok(Some(target))
        None =>
          Err(
            "`--target` is `<platform>/<device family>`, each lowercase as its vendor names it (`ios/iphone`, `ipados/ipad`, `macos/mac`), not `\{code}`",
          )
      }
  }
}

///|
/// Whether `--accept` lets the flow's target accept compatibility mode:
/// `None` when it is not given. The parser refused any other value.
fn accept(args : @argparse.Matches) -> Bool? {
  given(args, "accept").map(environments => environments == "compatibility")
}

///|
/// The features `--needs` names, comma-separated; `none` is none of them.
fn needs(text : String) -> FixedArray[String] {
  if text == "none" {
    return []
  }
  FixedArray::from_array(
    text.split(",").map(need => need.trim().to_owned()).to_array(),
  )
}

///|
/// The lines of an argument that takes one thing per line, none empty.
fn lines(args : @argparse.Matches, name : String) -> Array[String]? {
  given(args, name).map(text => {
    text
    .split("\n")
    .map(line => line.trim().to_owned())
    .filter(line => line != "")
    .to_array()
  })
}

///|
/// Why `command` cannot run with `args`: the options of `others` are for its
/// other verbs.
fn misplaced(
  args : @argparse.Matches,
  command : String,
  others : Array[String],
) -> String? {
  let given = others.filter(name => {
    value(args, name) != "" || args.flags.get(name) == Some(true)
  })
  if given.is_empty() {
    None
  } else {
    Some("`\{command}` takes no \{given.map(name => "`--\{name}`").join(", ")}")
  }
}

///|
/// The verb of `explore` that `args` ask for, on `flow`.
fn explore(
  args : @argparse.Matches,
  flow : String,
) -> Result[@core.ExploreVerb, String] {
  if flow == "" {
    return Err("`explore` takes `--flow`, the flow it is about")
  }
  if value(args, "verb") == "begin" {
    if misplaced(
        args,
        "explore begin",
        ["cutoff", "basis", "timeout", ..recording],
      )
      is Some(why) {
      return Err(why)
    }
    let steps = []
    for line in lines(args, "steps").unwrap_or([]) {
      guard line.split("|").to_array() is [place, name, description] &&
        place.split_once(":") is Some((screen, state)) else {
        return Err(
          "a step of `--steps` is `<screen>: <state> | <name> | <description>`, not `\{line}`",
        )
      }
      steps.push(@ledger.Step::{
        name: name.trim().to_owned(),
        description: description.trim().to_owned(),
        screen: screen.trim().to_owned(),
        state: state.trim().to_owned(),
      })
    }
    let edit : @core.FlowEdit = {
      title: given(args, "title"),
      description: given(args, "description"),
      engine: coded(args, "engine", @ledger.Engine::all()),
      script: given(args, "script"),
      steps: if steps.is_empty() {
        None
      } else {
        Some(FixedArray::from_array(steps))
      },
      order: match given(args, "order").map(@core.flow_order) {
        None => None
        Some(Ok(order)) => Some(order)
        Some(Err(why)) => return Err(why)
      },
      target: match target(args) {
        Ok(target) => target
        Err(why) => return Err(why)
      },
      accept: accept(args),
      needs: given(args, "needs").map(needs),
    }
    return Ok(Begin(flow~, edit~))
  }
  let others = [
    "title", "description", "engine", "script", "steps", "order", "needs",
  ]
  if value(args, "verb") == "record" {
    return record(args, flow, [..others, "cutoff", "basis", "timeout"])
  }
  let others = [..others, "target", "accept", ..recording]
  if value(args, "verb") == "review" {
    if misplaced(args, "explore review", [..others, "cutoff", "basis"])
      is Some(why) {
      return Err(why)
    }
    let timeout = given(args, "timeout").unwrap_or("30m")
    return @core.up_timeout(value(args, "up-timeout")).map(up_timeout => {
      Review(flow~, timeout~, up_timeout~)
    })
  }
  let others = [..others, "timeout"]
  if misplaced(args, "explore done", others) is Some(why) {
    return Err(why)
  }
  let cutoff = match
    (coded(args, "cutoff", @core.Cause::all()), given(args, "basis")) {
    (Some(cause), Some(basis)) => Some((cause, basis))
    (None, None) => None
    _ => return Err("`--cutoff` and `--basis` are given together")
  }
  @core.up_timeout(value(args, "up-timeout")).map(up_timeout => {
    Done(flow~, cutoff~, up_timeout~)
  })
}

///|
/// The options of `explore record` alone.
let recording : Array[String] = [
  "trace", "recording", "finding", "session", "substitute",
]

///|
/// `explore record` on `flow` as `args` ask for it; `others` are the options
/// of the other verbs.
fn record(
  args : @argparse.Matches,
  flow : String,
  others : Array[String],
) -> Result[@core.ExploreVerb, String] {
  // A recording defines the flow: what `begin` sets of it, but its steps.
  let (command, others) = match given(args, "recording") {
    Some(_) =>
      (
        "explore record --recording",
        [
          ..others.filter(name => {
            !["title", "description", "script"].contains(name)
          }),
          "trace",
          "session",
        ],
      )
    None => ("explore record", [..others, "target", "accept"])
  }
  if misplaced(args, command, others) is Some(why) {
    return Err(why)
  }
  let source = match given(args, "recording") {
    Some(recording) => Some(recording)
    None => given(args, "trace")
  }
  guard given(args, "finding") is Some(finding) && source is Some(source) else {
    return Err(
      "`explore record` takes `--trace` or `--recording`, and `--finding`",
    )
  }
  let substitutes = []
  for given in args.values.get("substitute").unwrap_or([]) {
    guard given.split_once("=") is Some((target, text)) &&
      target.length() > 0 &&
      text.length() > 0 else {
      return Err(
        "`--substitute` is `<semantic-id>=<text>`, both given, not `\{given}`",
      )
    }
    substitutes.push(@core.Substitute::{
      target: target.to_owned(),
      text: text.to_owned(),
    })
  }
  let substitutes = FixedArray::from_array(substitutes)
  if given(args, "recording") is Some(_) {
    return Ok(
      Recording(
        flow~,
        recording=source,
        finding~,
        edit={
          title: given(args, "title"),
          description: given(args, "description"),
          engine: None,
          script: given(args, "script"),
          steps: None,
          order: None,
          target: match target(args) {
            Ok(target) => target
            Err(why) => return Err(why)
          },
          accept: accept(args),
          needs: None,
        },
        substitutes~,
      ),
    )
  }
  Ok(
    Record(
      flow~,
      trace=source,
      finding~,
      session=given(args, "session"),
      substitutes~,
    ),
  )
}

///|
/// The verb of `finding` that `args` ask for, on `flow`.
fn finding(
  args : @argparse.Matches,
  flow : String,
) -> Result[@core.FindingVerb, String] {
  let verb = value(args, "verb")
  let id = value(args, "finding")
  let kind = coded(args, "kind", @ledger.Kind::all())
  let fields = ["severity", "should-hold", "seen", "repro"]
  let others = match verb {
    "list" => [..fields, "why"]
    "add" => ["open", "why"]
    "update" => ["kind", "open", "why"]
    _ => ["kind", "open", ..fields]
  }
  if misplaced(args, "finding \{verb}", others) is Some(why) {
    return Err(why)
  }
  if verb == "list" {
    if id != "" {
      return Err("`finding list` takes no finding")
    }
    let open = args.flags.get("open") == Some(true)
    return Ok(List(flow=given(args, "flow"), kind~, open~))
  }
  if id == "" || flow == "" {
    return Err("`finding \{verb}` takes the finding's id and its `--flow`")
  }
  let edit : @core.FindingEdit = {
    severity: coded(args, "severity", @ledger.Severity::all()),
    should_hold: given(args, "should-hold"),
    seen: given(args, "seen"),
    repro: lines(args, "repro").map(steps => FixedArray::from_array(steps)),
  }
  match (verb, kind, given(args, "why")) {
    ("add", Some(kind), _) => Ok(Add(flow~, id~, kind~, edit~))
    ("add", None, _) => Err("`finding add` takes `--kind`")
    ("update", _, _) => Ok(Update(flow~, id~, edit~))
    (_, _, Some(why)) => Ok(Withdraw(flow~, id~, why~))
    _ => Err("`finding withdraw` takes `--why`, its reason")
  }
}

///|
/// The verb of `fix` that `args` ask for, on `flow`.
fn fix(
  args : @argparse.Matches,
  flow : String,
) -> Result[@core.FixVerb, String] {
  let verb = value(args, "verb")
  let id = value(args, "finding")
  if id == "" || flow == "" {
    return Err("`fix \{verb}` takes the defect's id and its `--flow`")
  }
  if verb == "done" {
    if misplaced(args, "fix done", ["issue"]) is Some(why) {
      return Err(why)
    }
    return @core.up_timeout(value(args, "up-timeout")).map(up_timeout => {
      Done(flow~, id~, up_timeout~)
    })
  }
  match given(args, "issue") {
    Some(issue) => @core.issue(issue).map(issue => Filed(flow~, id~, issue~))
    None => Err("`fix filed` takes `--issue`, `<checkout>#<n>`")
  }
}

///|
/// The verb of `ios` that `args` ask for.
fn ios(args : @argparse.Matches) -> Result[@core.IosVerb, String] {
  let verb = value(args, "verb")
  if verb != "screen" &&
    misplaced(args, "ios \{verb}", ["quality"]) is Some(why) {
    return Err(why)
  }
  match (verb, value(args, "action")) {
    ("session", "start") =>
      @core.up_timeout(value(args, "up-timeout")).map(up_timeout => {
        Start(up_timeout~)
      })
    ("session", "stop") => Ok(Stop)
    ("session", _) => Err("`ios session` takes `start` or `stop`")
    ("screen", "") =>
      Ok(
        Look(
          quality=coded(args, "quality", @core.Quality::all()).unwrap_or(Low),
        ),
      )
    ("wda", "") => Ok(BuildWda)
    (verb, _) => Err("`ios \{verb}` takes no action")
  }
}

///|
/// The request `command` asks for with `args`, or why it cannot be one.
fn request(
  command : Command,
  args : @argparse.Matches,
) -> Result[@core.Request, String] {
  let dir = match value(args, "dir") {
    "" => "."
    dir => dir
  }
  let flow = value(args, "flow")
  match command {
    Doctor => Ok(Doctor(dir~))
    Check => Ok(Check(dir~, open=args.flags.get("open") == Some(true)))
    Fix => fix(args, flow).map(verb => Fix(verb~, dir~))
    Lightbox =>
      match given(args, "language") {
        Some(tag) if !@ledger.is_language(tag) =>
          Err(
            "`--language` is a language tag, such as `en` or `zh-Hans`, not `\{tag}`",
          )
        language => Ok(LightboxFlows(language~, dir~))
      }
    Ios => ios(args).map(verb => Ios(verb~, dir~))
    Flow => {
      let verb = value(args, "verb")
      let engine = coded(args, "engine", @ledger.Engine::all())
      if verb != "import" && engine is Some(_) {
        return Err("`flow \{verb}` takes no `--engine`")
      }
      match (verb, flow) {
        ("import", "") =>
          Err("`flow import` takes the file, `\{@ledger.flows_file}`")
        ("import", file) =>
          Ok(
            Flow(verb=Import(file~, engine=engine.unwrap_or(Playwright)), dir~),
          )
        ("list", "") => Ok(Flow(verb=List, dir~))
        ("list", _) => Err("`flow list` takes no flow")
        ("show", "") => Err("`flow show` takes the flow to show")
        (_, flow) => Ok(Flow(verb=Show(flow~), dir~))
      }
    }
    Explore => explore(args, flow).map(verb => Explore(verb~, dir~))
    Finding => finding(args, flow).map(verb => Finding(verb~, dir~))
    Replay => {
      let flows = if flow == "" {
        []
      } else {
        flow.split(",").map(name => name.trim().to_owned()).to_array()
      }
      if flows.contains("") {
        return Err("`--flow` takes flow names, comma-separated, none empty")
      }
      match @core.up_timeout(value(args, "up-timeout")) {
        Ok(up_timeout) =>
          Ok(
            Replay(
              flows=FixedArray::from_array(flows),
              up_timeout~,
              lightbox=args.flags.get("lightbox") == Some(true),
              dir~,
            ),
          )
        Err(why) => Err(why)
      }
    }
    Help => Err("`help` is not a request")
  }
}

///|
/// Entry point: parse argv into a `Request`, carry it to `handle`, print its
/// `Answer` with the exit code it derives.
async fn main {
  let argv = @env.args()[1:].to_owned()
  if argv == ["--version"] {
    @output.markdown("\{@core.binary} \{version}")
    return
  }
  let manual = manual()
  match manual.parse(argv, env=@env.get_env_vars()) {
    Answer(text) => @output.markdown(text)
    Refused(why) => finish(@core.Answer::usage(why))
    Run(Help, args) => help(manual, args)
    Run(command, args) =>
      match request(command, args) {
        Ok(request) => finish(@service.handle(request))
        Err(why) => finish(@core.Answer::usage(why))
      }
  }
}

///|
/// The one value an argument was given; empty when it was given none.
fn value(args : @argparse.Matches, name : String) -> String {
  match args.values.get(name) {
    Some([value, ..]) => value
    _ => ""
  }
}
