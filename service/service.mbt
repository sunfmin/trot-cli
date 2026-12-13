///|
/// Answers every command: the one function the binary carries a `Request`
/// to. It reads the product's repository at the request's `dir` on this
/// machine (the ledger under `qa/`, each flow's script, and for `doctor`
/// `qa/up.sh`, package.json and node_modules), and asks the core. `replay`,
/// `explore done`, `explore review` and `fix done` run the product and its
/// flows; `explore record` writes a scene flow's script from a trace, or
/// from a Moonlight recording (stdin's for `-`) its definition and script;
/// `replay`, `explore begin`, `explore done`, `fix`, `flow import` and
/// `finding`'s verbs but `list` write the ledger, and `lightbox flows`
/// lightbox's flow file. `replay --lightbox` and `explore review` run
/// lightbox. `ios` runs Appium on a simulator of agent-xcode's pool, as each of
/// those that run a flow does for an iOS one.
pub async fn handle(request : @core.Request) -> @core.Answer {
  let dir = request.dir()
  let tree = tree(dir)
  let ledger = @ledger.read(tree)
  match request {
    Replay(up_timeout~, lightbox~, ..) =>
      replay(
        request,
        tree,
        ledger,
        scripts(dir, ledger),
        up_timeout.get(),
        lightbox,
      )
    Explore(verb=Review(timeout~, up_timeout~, ..), ..) =>
      review(
        request,
        tree,
        ledger,
        scripts(dir, ledger),
        timeout,
        up_timeout.get(),
      )
    Flow(verb=Import(file~, engine~), ..) =>
      write(
        dir,
        @core.import_flows(dir, ledger, file, text("\{dir}/\{file}"), engine),
      )
    LightboxFlows(language~, ..) =>
      write(dir, @core.lightbox_flows(dir, ledger, language))
    Explore(verb=Done(cutoff~, up_timeout~, ..), ..) =>
      trial(
        request,
        tree,
        ledger,
        scripts(dir, ledger),
        cutoff,
        up_timeout.get(),
      )
    Fix(verb=Done(up_timeout~, ..), ..) =>
      fix(request, tree, ledger, scripts(dir, ledger), up_timeout.get())
    Explore(verb=Record(flow~, trace~, finding~, session~, substitutes~), ..) =>
      match
        @core.record_script(
          dir,
          ledger,
          flow,
          trace,
          text(from_root(dir, trace)),
          finding~,
          session~,
          substitutes~,
        ) {
        Ok((answer, script, written)) => {
          write_script(dir, script, written)
          answer
        }
        Err(refused) => refused
      }
    Explore(
      verb=Recording(flow~, recording~, finding~, edit~, substitutes~),
      ..
    ) => {
      let read = if recording == "-" {
        Some(@utf8.decode(@stdio.stdin.read_all())) catch {
          _ => None
        }
      } else {
        text(from_root(dir, recording))
      }
      match
        @core.record_flow(
          dir,
          ledger,
          flow,
          recording,
          read,
          finding~,
          edit~,
          substitutes~,
          scripts=scripts(dir, ledger),
          today=today(),
        ) {
        Ok((answer, files, script, written)) => {
          write_script(dir, script, written)
          write(dir, (answer, files))
        }
        Err(refused) => refused
      }
    }
    Explore(verb=Begin(..), ..)
    | Fix(verb=Filed(..), ..)
    | Finding(verb=Add(..) | Update(..) | Withdraw(..), ..) =>
      write(dir, @core.record(request, ledger, today()))
    Ios(verb~, ..) => ios(@fs.realpath(dir), verb)
    Doctor(_) => {
      let installed = []
      for name in @core.needed(ledger) {
        installed.push(@ledger.File::{
          path: name,
          text: text("\{dir}/node_modules/\{name}/package.json"),
        })
      }
      @core.doctor(
        dir,
        ledger,
        up(dir),
        text("\{dir}/package.json"),
        FixedArray::from_array(installed),
        if ledger.engines().iter().any(engine => engine.leases()) {
          let leases = output("agent-xcode", ["simulator", "status"]) is Ok(_)
          Some((leases, wda(dir).0))
        } else {
          None
        },
        profile?=text(
          "\{dir}/node_modules/moonlight-protocol/profile/moonlight.profile.json",
        ),
      )
    }
    _ => @core.answer(request, tree, ledger, scripts(dir, ledger))
  }
}

///|
/// Today's date, `YYYY-MM-DD`, as a change of status carries it.
async fn today() -> String {
  @process.run("date", ["+%F"], stdout=Collect).stdout_text().trim().to_owned()
}

///|
/// The path of `path`, given from the repository at `dir` unless absolute.
fn from_root(dir : String, path : String) -> String {
  if path.has_prefix("/") {
    path
  } else {
    "\{dir}/\{path}"
  }
}

///|
/// Writes the recorded script `written` at `script`, from the repository at
/// `dir`, its directories made.
async fn write_script(dir : String, script : String, written : String) -> Unit {
  let path = "\{dir}/\{script}"
  if path.rev_find("/") is Some(at) {
    @fs.mkdir(path.clamped_view(end=at), recursive=true, allow_existing=true)
  }
  @fs.write_text(path, written)
}

///|
/// Writes the files of `answered` in the product at `dir`, each whole: beside
/// itself, then renamed over it. Answers its answer.
async fn write(
  dir : String,
  answered : (@core.Answer, Array[@core.Write]),
) -> @core.Answer {
  let (answer, writes) = answered
  for file in writes {
    let path = "\{dir}/\{file.0}"
    if path.rev_find("/") is Some(at) {
      @fs.mkdir(path.clamped_view(end=at), recursive=true, allow_existing=true)
    }
    let beside = "\{path}.writing"
    @fs.write_text(beside, @ledger.file_text(file.1))
    @fs.rename(beside, path, replace=true)
  }
  answer
}

///|
/// The text of the regular file at `path`: `None` when it is not one, or
/// cannot be read as text.
async fn text(path : String) -> String? {
  try {
    if @fs.exists(path) && @fs.kind(path) is Regular {
      Some(@fs.read_text(path))
    } else {
      None
    }
  } catch {
    _ => None
  }
}

///|
/// What is at `qa/up.sh`.
async fn up(dir : String) -> @core.Up {
  let path = "\{dir}/\{@core.up_script}"
  try {
    if !@fs.exists(path) || !(@fs.kind(path) is Regular) {
      Missing
    } else if @fs.can_execute(path) {
      Ready
    } else {
      NotExecutable
    }
  } catch {
    _ => Missing
  }
}

///|
/// The ledger's files under `qa/` at `dir`: every path, and the text of each
/// JSON file under `qa/flows/`; and lightbox's flow file.
async fn tree(dir : String) -> @ledger.Tree {
  let qa = "\{dir}/\{@ledger.qa_dir}"
  let flows_file = text("\{dir}/\{@ledger.flows_file}")
  let exists = try @fs.exists(qa) && @fs.kind(qa) is Directory catch {
    _ => false
  }
  if !exists {
    return { exists: false, files: [], flows_file, }
  }
  let files = []
  walk(dir, @ledger.qa_dir, files)
  { exists: true, files: FixedArray::from_array(files), flows_file, }
}

///|
/// Adds every file under `dir/sub` to `files`, its path from `dir`, the
/// text of each JSON file under `qa/flows/` read.
async fn walk(dir : String, sub : String, files : Array[@ledger.File]) -> Unit {
  let names = @fs.readdir("\{dir}/\{sub}", include_hidden=true) catch {
    _ => return
  }
  for name in names {
    let path = "\{sub}/\{name}"
    let kind = @fs.kind("\{dir}/\{path}") catch { _ => continue }
    match kind {
      Directory => walk(dir, path, files)
      _ => {
        let read = path.has_prefix(@ledger.flows_dir + "/") &&
          path.has_suffix(".json")
        files.push({
          path,
          text: if read {
            text("\{dir}/\{path}")
          } else {
            None
          },
        })
      }
    }
  }
}

///|
/// Each flow's script, its text when it is a file of the repository.
async fn scripts(
  dir : String,
  ledger : @ledger.Ledger,
) -> FixedArray[@ledger.File] {
  let scripts = []
  for entry in ledger.entries {
    if entry.flow.script is Some(path) {
      scripts.push(@ledger.File::{ path, text: text("\{dir}/\{path}"), })
    }
  }
  FixedArray::from_array(scripts)
}
