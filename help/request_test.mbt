///|
/// A tool's commands: `note`, a request with two verbs and the arguments
/// given beside its own; `help`, the binary's own; `feed`, a stream; and
/// `export`, whose answer is for a program.
priv enum Toy {
  Note(Array[@help.Arg])
  Manual
  Feed
  Export
}

///|
impl @help.Command for Toy with fn help(self) {
  match self {
    Note(more) =>
      @help.CommandHelp::new(
        "note",
        group="Run by the agent",
        text="Keeps notes.",
        args=[
          @help.Arg::positional("verb", help="What to do.", values=[
            (
              "add", "Adds one note to the list the tool keeps, its text as given, after every other.",
            ),
            ("list", "Lists them."),
          ]),
          @help.Arg::option("text", help="The note.", field=Text, verbs=["add"]),
          @help.Arg::option("since", help="The first.", field=Optional(Whole), verbs=[
            "list",
          ]),
          @help.Arg::flag("dry-run", help="Writes nothing.", field=Switch),
          ..more,
        ],
      )
    Manual =>
      @help.CommandHelp::new(
        "help",
        group="Run by the agent",
        text="Shows the manual.",
        request=false,
      )
    Feed =>
      @help.CommandHelp::new(
        "feed",
        group="Run by the agent",
        text="Follows the notes.",
        stream=true,
      )
    Export =>
      @help.CommandHelp::new(
        "export",
        group="Run by the agent",
        text="Exports the notes.",
        json=true,
      )
  }
}

///|
fn toy(more : Array[@help.Arg]) -> @help.Help[Toy] {
  @help.Help::new("toy", text="A toy.", commands=[Note(more), Manual])
}

///|
/// What `argv` asks as its request's JSON, or why it is none.
fn asked(argv : Array[String]) -> Result[Json, String] raise {
  let toy = toy([])
  guard toy.parse(argv) is Run(command, args) else {
    fail("`\{argv.join(" ")}` is refused")
  }
  toy.request(command, args)
}

///|
test "a request holds its verb's fields and those beside every verb, an empty value none" {
  assert_eq(
    asked(["note", "add", "--text", "milk", "--dry-run"]),
    Ok({ "command": "note", "verb": "add", "text": "milk", "dry_run": true }),
  )
  assert_eq(
    asked(["note", "list", "--since", "4"]),
    Ok({ "command": "note", "verb": "list", "since": 4, "dry_run": false }),
  )
  assert_eq(
    asked(["note", "list", "--since", ""]),
    Ok({
      "command": "note",
      "verb": "list",
      "since": Json::null(),
      "dry_run": false,
    }),
  )
  assert_eq(asked(["note", "add"]), Err("`toy note add` takes `--text <text>`"))
}

///|
test "the manual's check takes fields declared right, and names a flag's of another type and a verb there is not" {
  @help.check(toy([]))
  let faults = try
    @help.check(
      toy([
        @help.Arg::flag("loud", help="Aloud.", field=Text),
        @help.Arg::option("to", help="Whom.", field=Text, verbs=["send"]),
      ]),
    )
  catch {
    @help.Faults(faults) => faults
  } noraise {
    _ => []
  }
  assert_eq(faults, [
    "`--loud` of `toy note`: a flag's field, and only a flag's, is `Switch`", "`--to <to>` of `toy note`: no verb `send`; its verbs are `add`, `list`",
  ])
}

///|
test "the manual's check names a heading a topic may not have, one in a code block none" {
  let faults = (markdown : String) => {
    try @help.check(toy([]).topic(@help.Topic::new("notes", markdown))) catch {
      @help.Faults(faults) => faults
    } noraise {
      _ => []
    }
  }
  assert_eq(faults("Notes.\n\n## Kept\n\n```\n# a comment\n```"), [])
  let title = faults("Notes.\n\n# Kept")
  assert_true(
    title is [fault] && fault.contains("a `#` heading"),
    msg=title.join("\n"),
  )
  let deep = faults("Notes.\n\n###### Kept")
  assert_true(
    deep is [fault] && fault.contains("`###### Kept` would sit past `######`"),
    msg=deep.join("\n"),
  )
}

///|
test "the request's source has a variant per request, its verbs an enum of their own, documented within 80 columns" {
  let source = toy([]).request_source(rewrite="toy rewrite")
  guard source.find("pub(all) enum Request") is Some(start) &&
    source.find("///|\n/// The request as JSON") is Some(end) else {
    fail(source)
  }
  inspect(
    source[start:end],
    content=(
      #|pub(all) enum Request {
      #|  /// `note`, as `--help` says.
      #|  Note(NoteVerb, dry_run~ : Bool)
      #|}
      #|
      #|///|
      #|/// The verbs of `note`.
      #|#derive(Eq, Debug)
      #|pub(all) enum NoteVerb {
      #|  /// `note add`: Adds one note to the list the tool keeps, its text as given,
      #|  /// after every other.
      #|  Add(text~ : String)
      #|  /// `note list`: Lists them.
      #|  List(since~ : Int32?)
      #|}
      #|
      #|
    ),
  )
}

///|
/// A request read as the generated `FromJson` reads one: `note add`, its
/// `text` needed, `since` optional, `dry-run` a flag left out when false.
#derive(Eq, Debug)
priv struct Noted {
  verb : String?
  text : String
  since : Int32?
  dry_run : Bool
}

///|
impl @json.FromJson for Noted with fn from_json(json, path) {
  let fields = @help.Fields::new(json, path)
  let noted = match (fields.command(), fields.verb()) {
    ("note", verb) =>
      {
        verb,
        text: fields.need("text"),
        since: fields.optional("since"),
        dry_run: fields.or("dry-run", false),
      }
    (command, verb) => raise fields.unknown(command, verb)
  }
  fields.end()
  noted
}

///|
/// What reading `json` as a `Noted` answers: the request, or why not.
fn noted(json : Json) -> Result[Noted, String] {
  let noted : Noted = @json.from_json(json) catch {
    @json.JsonDecodeError((_, why)) => return Err(why)
  }
  Ok(noted)
}

///|
test "a request's fields read what it holds, and refuse a key it does not take, a missing one, a wrong verb or command" {
  assert_eq(
    noted({
      "command": "note",
      "verb": "add",
      "text": "milk",
      "since": 3,
      "dry-run": true,
    }),
    Ok({ verb: Some("add"), text: "milk", since: Some(3), dry_run: true, }),
  )
  assert_eq(
    noted({ "command": "note", "text": "milk", "since": null }),
    Ok({ verb: None, text: "milk", since: None, dry_run: false, }),
  )
  assert_eq(
    noted({ "command": "note", "text": "milk", "colour": "red" }),
    Err("the request has a key it does not take: `colour`"),
  )
  assert_eq(
    noted({ "command": "note", "verb": "add" }),
    Err("the request names no `text`"),
  )
  assert_eq(
    noted({ "command": "note", "verb": 1, "text": "milk" }),
    Err("a request's `verb` is a string"),
  )
  assert_eq(
    noted({ "command": "list", "verb": "all" }),
    Err("no command `list all`"),
  )
  assert_eq(noted({ "command": "list" }), Err("no command `list`"))
  assert_eq(noted([]), Err("a request is an object naming its `command`"))
  assert_eq(
    noted({ "verb": "add" }),
    Err("a request is an object naming its `command`"),
  )
}

///|
test "an optional field is its value or null, never MoonBit's array" {
  assert_eq(@help.nullable(Some(4)), Json::number(4))
  assert_eq(@help.nullable((None : Int32?)), Json::null())
}

///|
test "JSON is answered where `--json` asks it, and by a stream or a command for a program without it; the manual lists the flag once" {
  let toy : @help.Help[Toy] = @help.Help::new("toy", text="A toy.", commands=[
    Note([]),
    Feed,
    Export,
  ])
  assert_false(toy.json(["note", "list"]))
  assert_true(toy.json(["note", "list", "--json"]))
  assert_true(toy.json(["feed"]))
  assert_true(toy.json(["export"]))
  let manual = toy.manual()
  let always = "These answer JSON with or without it: `feed`, `export`."
  assert_eq(manual.split(always).count(), 2, msg=manual)
}

///|
test "the manual's check refuses a `--json` declared by hand, the tool's or one command's" {
  let by_hand = @help.Arg::flag("json", help="Answers JSON.", field=Switch)
  let refused = (help : @help.Help[Toy]) => {
    try @help.check(help) catch {
      @help.Faults(faults) =>
        faults.iter().any(fault => fault.contains("is declared by hand"))
    } noraise {
      _ => false
    }
  }
  assert_true(refused(toy([by_hand])))
  assert_true(
    refused(
      @help.Help::new("toy", text="A toy.", args=[by_hand], commands=[Note([])]),
    ),
  )
}

///|
test "a text of several lines is indented under its key, an empty line left empty" {
  assert_eq(@help.words({ "text": "milk\n\neggs" }), "text:\n  milk\n\n  eggs")
}
