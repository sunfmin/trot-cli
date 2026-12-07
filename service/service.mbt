///|
/// Answers every command: the one function the binary carries a `Request`
/// to. It reads the product's repository at the request's `dir` on this
/// machine (the ledger under `qa/`, each flow's script, and for `doctor`
/// `qa/up.sh`, package.json and node_modules), and asks the core. Only
/// `replay` acts: it runs the product and its flows, and writes each flow's
/// replay record.
pub async fn handle(request : @core.Request) -> @core.Answer {
  let dir = request.dir()
  let tree = tree(dir)
  let ledger = @ledger.read(tree)
  match request {
    Replay(up_timeout~, ..) =>
      replay(request, tree, ledger, scripts(dir, ledger), up_timeout.get())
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
      )
    }
    _ => @core.answer(request, tree, ledger, scripts(dir, ledger))
  }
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
/// JSON file under `qa/flows/`.
async fn tree(dir : String) -> @ledger.Tree {
  let qa = "\{dir}/\{@ledger.qa_dir}"
  let exists = try @fs.exists(qa) && @fs.kind(qa) is Directory catch {
    _ => false
  }
  if !exists {
    return { exists: false, files: [], }
  }
  let files = []
  walk(dir, @ledger.qa_dir, files)
  { exists: true, files: FixedArray::from_array(files), }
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
    scripts.push(@ledger.File::{
      path: entry.flow.script,
      text: text("\{dir}/\{entry.flow.script}"),
    })
  }
  FixedArray::from_array(scripts)
}
