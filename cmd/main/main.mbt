///|
/// Who runs a command: the agent.
let by_the_agent : String = "Run by the agent"

///|
/// The binary's commands, each answering its help.
enum Command {
  Doctor
  Check
  Flow
  Finding
  Help
}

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
          #|It reads, on this machine: the ledger under `qa/` (each rule a single file keeps); `qa/up.sh`, which must be there and executable; and, when a flow of that engine exists, the npm packages the engine needs, pinned to one exact version in the product's package.json and installed at it in its node_modules. trot-cli carries no Node of its own: the product's node_modules hold its Playwright and Appium. The engines and their packages:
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
          #|Checks the whole ledger, for the product's gate to run: every file in its shape, and the rules between files. Reads the ledger under `qa/` at `--dir` (`.` when not given) and each flow's script, writes nothing.
          #|
          #|A ledger that keeps every rule answers `{"checked": {"flows": 2, "findings": 5, "decisions": 1}}`, exit 0. One that breaks a rule answers it as a refusal, `{"error": "…", "faults": [{"code": "<rule>", "message": "`<file>` …", "fix": "…"}]}`, every rule broken at once, each message opening with the file, exit {const:ledger_exit}. The rules:
          #|
          #|{table:rule}
          #|
          #|A script names a finding as `[finding:<id>]`, best in the title of the test that asserts it: `test('[finding:cart-total] the total follows the quantity', …)`.
        ),
      )
    Flow =>
      @help.CommandHelp::new(
        "flow",
        group=by_the_agent,
        text=(
            #|Lists the ledger's flows, or shows one whole.
            #|
            #|`flow list` answers `{"flows": [<flow>, …]}`, each as its `flow.json` holds it, sorted by name. `flow show <flow>` answers `{"flow": <flow>, "findings": [<finding>, …], "decisions": [<decision>, …]}`; a flow the ledger has not is refused `no_flow`, exit 4.
            #|
          ) +
          reads_ledger,
        args=[
          @help.Arg::positional("verb", help="What to do.", values=[
            ("list", "Every flow's definition."),
            ("show", "One flow, its findings and its decisions."),
          ]),
          @help.Arg::positional(
            "flow",
            help="The flow `show` shows: its name.",
            required=false,
          ),
        ],
      )
    Finding =>
      @help.CommandHelp::new(
        "finding",
        group=by_the_agent,
        text=(
            #|Lists the ledger's findings, of every flow or of one.
            #|
            #|`finding list` answers `{"findings": [{"flow": "<flow>", "finding": <finding>}, …]}`, by flow, then by id; its status is its `history`'s last. `--flow` names a flow the ledger has not: refused `no_flow`, exit 4.
            #|
          ) +
          reads_ledger,
        args=[
          @help.Arg::positional("verb", help="What to do.", values=[
            ("list", "The findings, each with its flow."),
          ]),
          @help.Arg::option(
            "flow",
            help="Only this flow's findings.",
            value_name="FLOW",
          ),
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
    #|- `qa/flows/<flow>/findings/<id>.json`: one finding of the flow, its file named by its `id`.
    #|- `qa/flows/<flow>/decisions/<id>.json`: one decision taken for the flow, its file named by its `id`.
    #|- `qa/up.sh`: starts the product, `qa/up.sh <port>`, listening on 127.0.0.1 at that port until stopped.
    #|
    #|Screenshots are never in the ledger: lightbox holds them. Run artifacts (logs) go under `~/.cache/trot-cli/`. A name or an id is lowercase letters, digits and `-`, a letter or digit first.
    #|
    #|## Their shapes
    #|
    #|Every file opens with its `kind`, `trot-cli.flow`, `trot-cli.finding` or `trot-cli.decision`, and the format's `version`, {const:format_version}. A field it does not know, a field missing, empty or of the wrong type is refused, never ignored.
    #|
    #|A flow: `{"kind": "trot-cli.flow", "version": 1, "name": "checkout", "description": "A shopper buys what is in the cart", "engine": "playwright", "script": "e2e/checkout.spec.ts", "steps": [{"screen": "cart", "state": "two items"}, {"screen": "payment", "state": "card entered"}]}`. `script`, from the repository's root, replays the flow; `steps` has at least one. `engine` is one of:
    #|
    #|{table:engine}
    #|
    #|A finding: `{"kind": "trot-cli.finding", "version": 1, "id": "cart-total", "type": "defect", "should_hold": "The total follows the quantity", "seen": "The total stays at one item's price", "repro": ["add two items", "open the cart"], "history": [{"status": "open", "at": "2026-12-07", "issue": null, "reason": null}]}`. `type` is one of:
    #|
    #|{table:kind}
    #|
    #|Its `history` starts `open`, and its last change is where it stands. A status is one of:
    #|
    #|{table:status}
    #|
    #|A defect ends `fixed` (its replay red before the fix, green after), `filed` (its issue recorded) or `withdrawn` (its reason given).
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
      #|`trot-cli` explores a product's flows (web through Playwright, iOS through Appium and XCUITest), records each as a replayable flow with its findings, and replays them before a release, for an AI agent working one issue in one git worktree. It keeps the flows, findings and decisions in the product's repository under `qa/` (`trot-cli help ledger`), and hands its screenshots and the app's flow list to lightbox.
      #|
      #|Every command answers one JSON object on stdout. A refusal is `{"error": "…", "faults": [{"code": "…", "message": "…", "fix": "…"}]}`, its exit code the first fault's: 2 for `usage`, 4 for `no_flow`, and {const:ledger_exit} for each rule the ledger breaks, which is also how `check` answers what it finds. Each code is one of:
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
    commands=[Doctor, Check, Flow, Finding, Help],
  )
  .topic(ledger_topic)
  .table("refusal", @core.Refusal::all())
  .table("rule", @ledger.Rule::all())
  .table("engine", @ledger.Engine::all())
  .table("kind", @ledger.Kind::all())
  .table("status", @ledger.Status::all())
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
    Check => Ok(Check(dir~))
    Flow =>
      match (value(args, "verb"), flow) {
        ("list", "") => Ok(Flow(verb=List, dir~))
        ("list", _) => Err("`flow list` takes no flow")
        ("show", "") => Err("`flow show` takes the flow to show")
        (_, flow) => Ok(Flow(verb=Show(flow~), dir~))
      }
    Finding =>
      Ok(
        Finding(
          verb=List(flow=if flow == "" { None } else { Some(flow) }),
          dir~,
        ),
      )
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
