///|
/// Answers every command: the one function the binary carries a `Request`
/// to. It reads the product's repository at the request's `dir` on this
/// machine (the ledger under `qa/`, each flow's script, and for `doctor`
/// `qa/up.sh`, package.json and node_modules), and asks the core. It writes
/// nothing.
pub async fn handle(request : @core.Request) -> @core.Answer {
  let dir = request.dir()
  let tree = tree(dir)
  let ledger = @ledger.read(tree)
  match request {
    Doctor(_) => {
      let installed = []
      for engine in @core.engines(ledger) {
        for name in @core.packages(engine) {
          installed.push(@ledger.File::{
            path: name,
            text: text("\{dir}/node_modules/\{name}/package.json"),
          })
        }
      }
      @core.doctor(
        dir,
        ledger,
        up(dir),
        text("\{dir}/package.json"),
        FixedArray::from_array(installed),
      )
    }
    _ => {
      let scripts = []
      for entry in ledger.entries {
        scripts.push(@ledger.File::{
          path: entry.flow.script,
          text: text("\{dir}/\{entry.flow.script}"),
        })
      }
      @core.answer(request, tree, ledger, FixedArray::from_array(scripts))
    }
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
  let paths = []
  walk(dir, @ledger.qa_dir, paths)
  let files = []
  for path in paths {
    let read = path.has_prefix(@ledger.flows_dir + "/") &&
      path.has_suffix(".json")
    files.push(@ledger.File::{
      path,
      text: if read {
        text("\{dir}/\{path}")
      } else {
        None
      },
    })
  }
  { exists: true, files: FixedArray::from_array(files), }
}

///|
/// Adds every file under `dir/sub` to `paths`, each from `dir`.
async fn walk(dir : String, sub : String, paths : Array[String]) -> Unit {
  let names = @fs.readdir("\{dir}/\{sub}", include_hidden=true) catch {
    _ => return
  }
  for name in names {
    let path = "\{sub}/\{name}"
    let kind = @fs.kind("\{dir}/\{path}") catch { _ => continue }
    match kind {
      Directory => walk(dir, path, paths)
      _ => paths.push(path)
    }
  }
}
