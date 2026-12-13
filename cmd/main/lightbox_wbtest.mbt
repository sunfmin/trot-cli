///|
/// What the binary `exe` answers `args`, a shell's words, on the product at
/// `dir`, lightbox's store a file beside no one's: `env` is set for it.
async fn with_lightbox(
  dir : String,
  env : String,
  args : String,
  exe : String,
) -> (String, Json) {
  let exe = @fs.realpath(exe)
  let out = sh(
    dir,
    "code=0; env -u LIGHTBOX_SERVER \{env} '\{exe}' \{args} || code=$?; echo \"#$code\"",
  )
  guard out.split_once("\n#") is Some((json, code)) else { fail(out) }
  (code.trim().to_owned(), @json.parse(json))
}

///|
async test "check: flows_file for a lightbox.flows.json edited by hand or missing" {
  let edited = checkout_flows.replace(old="Check out", new="Pay")
  breaks(
    [("lightbox.flows.json", Some(edited))],
    "flows_file",
    "lightbox.flows.json",
  )
  breaks([("lightbox.flows.json", None)], "flows_file", "lightbox.flows.json")
}

///|
async test "check: step_unnamed for a step the script does not picture" {
  let spec = checkout_spec.replace(old="[step:Open the cart]", new="cart")
  breaks(
    [("e2e/checkout.spec.ts", Some(spec))],
    "step_unnamed",
    "e2e/checkout.spec.ts",
  )
}

///|
async test "lightbox flows: writes what check takes and refuses a title twice" {
  let exe = binary()
  let dir = product([("lightbox.flows.json", Some("{}"))])
  let flows = done(dir, ["lightbox", "flows"], exe)
  let file = @fs.read_text("\{dir}/lightbox.flows.json")
  ignore(done(dir, ["check"], exe))
  let twin = [
    "explore", "begin", "--flow", "twin", "--title", "Check out", "--description",
    "d", "--script", "e2e/checkout.spec.ts", "--steps", "cart: two items | Open the cart | d",
  ]
  ignore(done(dir, twin, exe))
  let (code, refused) = on(dir, ["lightbox", "flows"], exe)
  @fs.remove(dir, recursive=true)
  assert_eq(flows, { "flows": [@json.parse(checkout_flow)] })
  assert_eq(file, checkout_flows)
  assert_eq((code, refused_codes(refused)), (3, ["title_twice"]))
}

///|
async test "flow import: imealagent's five flows in order generate its file again" {
  let exe = binary()
  let dir = @fs.tmpdir(prefix="trot-cli-test-")
  let file = @fs.read_text(
    "\{module_root()}/testdata/imealagent/lightbox.flows.json",
  )
  @fs.write_text("\{dir}/lightbox.flows.json", file)
  let import_it = [
    "flow", "import", "lightbox.flows.json", "--engine", "appium",
  ]
  let imported = done(dir, import_it, exe)
  let (again, exists) = on(dir, import_it, exe)
  ignore(done(dir, ["lightbox", "flows"], exe))
  let generated = @fs.read_text("\{dir}/lightbox.flows.json")
  let checked = done(dir, ["check"], exe)
  @fs.write_text("\{dir}/other.json", "{\"kind\": \"lightbox.flows\"}")
  let (bad, faults) = on(dir, ["flow", "import", "other.json"], exe)
  @fs.remove(dir, recursive=true)
  guard (@json.from_json(imported) : @core.Answer) is Flows(flows~) else {
    fail(imported.stringify())
  }
  assert_eq(flows.map(f => (f.name, f.title, f.steps.length())), [
    ("sign-in", "Sign in", 3),
    ("capture-and-save", "Capture and save", 5),
    ("browse-and-search", "Browse and search", 6),
    ("report", "Report", 5),
    ("export-and-delete", "Export and delete", 5),
  ])
  assert_true(flows.iter().all(f => f.engine == Appium && f.script is None))
  assert_eq(@json.parse(generated), @json.parse(file))
  assert_eq(checked, {
    "checked": { "flows": 5, "findings": 0, "decisions": 0 },
  })
  assert_eq(again, 7)
  assert_eq(refused_codes(exists), ["flow_exists"])
  assert_eq((bad, refused_codes(faults)), (2, ["bad_flows"]))
}

///|
async test "lightbox flows --language: the ledger keeps it and check and lightbox take the file" {
  let exe = binary()
  let dir = product([])
  ignore(done(dir, ["lightbox", "flows", "--language", "zh-Hans"], exe))
  let set = @fs.read_text("\{dir}/lightbox.flows.json")
  // Kept: the next one is not told it again.
  ignore(done(dir, ["lightbox", "flows"], exe))
  let kept = @fs.read_text("\{dir}/lightbox.flows.json")
  ignore(done(dir, ["check"], exe))
  @fs.mkdir("\{dir}/shots")
  let added = sh(
    dir,
    (
      #|git init -q && git remote add origin https://localhost/trot/shop && git add -A
      #|git -c user.name=trot -c user.email=trot@localhost commit -qm shop
      #|echo iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg== | base64 -d > shots/a.png
      #|export LIGHTBOX_DB="$PWD/.git/lightbox.db"; unset LIGHTBOX_SERVER
      #|lightbox languages zh > .git/languages && lightbox add --submitter trot --dry-run shots
    ),
  )
  @fs.remove(dir, recursive=true)
  assert_eq(
    set,
    checkout_flows.replace(
      old="\"version\": 1,",
      new="\"version\": 1,\n  \"language\": \"zh-Hans\",",
    ),
  )
  assert_eq(kept, set)
  // lightbox read the language: labels in none, or in another, are a gap.
  assert_true(added.contains("step-without-picture"), msg=added)
  assert_false(added.contains("label-language"), msg=added)
}

///|
async test "check: schema for a labels.json whose language is no tag" {
  let labels = "{\"kind\": \"trot-cli.labels\", \"version\": 1, \"language\": \"zh_Hans\"}"
  breaks(
    [("qa/flows/labels.json", Some(labels))],
    "schema",
    "qa/flows/labels.json",
  )
}

///|
/// A hand-written flow file in `language`, a flow for each of `titles`.
fn flow_file(language : String, titles : Array[String]) -> String {
  let flows = titles.map(title => {
    "{\"name\": \"\{title}\", \"description\": \"d\", \"steps\": [{\"name\": \"n\", \"description\": \"d\", \"screen\": \"s\", \"state\": \"t\"}]}"
  })
  "{\"kind\": \"lightbox.flows\", \"version\": 1, \"language\": \"\{language}\", \"flows\": [\{flows.join(", ")}]}"
}

///|
async test "flow import: a file's language is the ledger's and one in another is refused" {
  let exe = binary()
  let dir = @fs.tmpdir(prefix="trot-cli-test-")
  let file = flow_file("zh-Hans", ["订位", "导出 PDF", "分享 PDF"])
  @fs.write_text("\{dir}/lightbox.flows.json", file)
  let imported = done(dir, ["flow", "import", "lightbox.flows.json"], exe)
  ignore(done(dir, ["lightbox", "flows"], exe))
  let generated = @fs.read_text("\{dir}/lightbox.flows.json")
  ignore(done(dir, ["check"], exe))
  let refused = []
  for
    other in [
      flow_file("de", ["Tisch buchen"]),
      flow_file("zh_Hans", ["Book"]),
      flow_file("zh-Hans", ["取消", "取消"]),
    ] {
    @fs.write_text("\{dir}/other.json", other)
    let (code, json) = on(dir, ["flow", "import", "other.json"], exe)
    refused.push((code, refused_codes(json)))
  }
  @fs.write_text("\{dir}/other.json", flow_file("zh-Hans", ["Book"]))
  ignore(done(dir, ["flow", "import", "other.json"], exe))
  @fs.remove(dir, recursive=true)
  guard (@json.from_json(imported) : @core.Answer) is Flows(flows~) else {
    fail(imported.stringify())
  }
  assert_eq(flows.map(f => f.name), ["flow-1", "pdf", "flow-3"])
  assert_eq(generated, @ledger.file_text(@json.parse(file)))
  assert_eq(refused, Array::make(3, (2, ["bad_flows"])))
}

///|
async test "replay --lightbox: one picture per step in lightbox and only its path and version in the ledger" {
  let exe = binary()
  let dir = shop([])
  let store = "LIGHTBOX_DB='\{dir}/.git/lightbox.db'"
  // Without an `origin` lightbox refuses them; the verdicts are kept.
  let (refused, why) = with_lightbox(dir, store, "replay --lightbox", exe)
  let kept = @fs.exists("\{dir}/qa/flows/browse/replay.json")
  ignore(sh(dir, "git remote add origin https://localhost/trot/shop"))
  let (code, json) = with_lightbox(dir, store, "replay --lightbox", exe)
  let record = @fs.read_text("\{dir}/qa/flows/checkout/replay.json")
  let left = @fs.exists("\{dir}/.trot-cli/lightbox")
  let status = sh(dir, "git status --porcelain")
  // lightbox's own view of what it holds.
  let stored = sh(
    dir, "sqlite3 .git/lightbox.db \"SELECT i.path, bi.screen, bi.state FROM batch_images bi JOIN images i ON i.id = bi.image ORDER BY i.path\"; sqlite3 .git/lightbox.db 'SELECT json_array_length(flows) FROM batches'",
  )
  @fs.remove(dir, recursive=true)
  assert_eq((refused, refused_codes(why)), ("11", ["lightbox"]))
  assert_true(why.stringify().contains("origin"), msg=why.stringify())
  assert_true(kept)
  assert_eq(code, "0", msg=json.stringify())
  guard (@json.from_json(json) : @core.Answer)
    is Replayed(lightbox=Some(handed), ..) else {
    fail(json.stringify())
  }
  assert_eq(handed.pictures.map(p => (p.flow, p.step, p.version, p.outcome)), [
    ("browse", "Open the shop", 1, "new"),
    ("checkout", "Open the shop", 1, "new"),
    ("checkout", "Add two mugs", 1, "new"),
  ])
  assert_eq(handed.missing, [])
  let at = ".trot-cli/lightbox"
  assert_eq(
    stored,
    (
      $|\{at}/browse/home-the-shop-open.png|home|the shop open
      $|\{at}/checkout/home-the-shop-open.png|home|the shop open
      $|\{at}/checkout/home-two-mugs-in-the-cart.png|home|two mugs in the cart
      $|2
      $|
    ),
  )
  let record : @ledger.Replay = @json.from_json(@json.parse(record))
  assert_eq(record.pictures, [
    {
      step: "Open the shop",
      path: "\{at}/checkout/home-the-shop-open.png",
      version: 1,
      environment: None,
    },
    {
      step: "Add two mugs",
      path: "\{at}/checkout/home-two-mugs-in-the-cart.png",
      version: 1,
      environment: None,
    },
  ])
  assert_false(left)
  assert_eq(
    status, "?? qa/flows/browse/replay.json\n?? qa/flows/checkout/replay.json\n",
  )
}

///|
/// A `lightbox` that answers a review as lightbox does once its person
/// submitted it, and says what it was given.
let reviewer : String =
  #|#!/bin/sh
  #|for dir; do :; done
  #|echo "$1 $2 $3 $4 $5" > "$SEEN"
  #|(cd "$dir" && find . -name '*.png') >> "$SEEN"
  #|echo '{"feedback": [], "summaries": [{"summary": "a revamp"}]}'
  #|

///|
async test "explore review: an untried draft's pictures go to lightbox review and its verdict is answered" {
  let exe = binary()
  let dir = exploring(cart_spec, exe)
  ignore(done(dir, ["lightbox", "flows"], exe))
  @fs.mkdir("\{dir}/.git/bin")
  @fs.write_text("\{dir}/.git/bin/lightbox", reviewer)
  @fs.chmod("\{dir}/.git/bin/lightbox", 0o755)
  let (code, json) = with_lightbox(
    dir,
    "SEEN='\{dir}/.git/seen' PATH=\"\{dir}/.git/bin:$PATH\"",
    "explore review --flow cart --timeout 2h",
    exe,
  )
  let seen = @fs.read_text("\{dir}/.git/seen")
  let tried = @fs.exists("\{dir}/qa/flows/cart/trial.json")
  @fs.remove(dir, recursive=true)
  assert_eq(code, "0", msg=json.stringify())
  assert_eq(json, {
    "review": { "feedback": [], "summaries": [{ "summary": "a revamp" }] },
  })
  assert_true(
    seen.has_prefix("review --submitter trot-cli explore --timeout 2h\n"),
    msg=seen,
  )
  assert_true(seen.contains("./cart/home-the-shop-open.png"), msg=seen)
  assert_true(seen.contains("./cart/home-two-mugs-in-the-cart.png"), msg=seen)
  assert_false(tried)
}
