///|
/// A tool of two commands: `note`, a request with two verbs, and `help`,
/// the binary's own. `arg` is one more argument of `note`.
priv enum Toy {
  Note(Array[@help.Arg])
  Manual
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
