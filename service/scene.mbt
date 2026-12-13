///|
/// What the provider at `port` of 127.0.0.1 answers to `path`: a POST of
/// `body`, or without one `verb`, as the whole JSON body; or why not,
/// `seconds` at most.
async fn provider(
  port : Int32,
  path : String,
  body? : Json,
  verb~ : @http.RequestMethod = Get,
  seconds~ : Int32 = 10,
) -> Result[Json, String] {
  let url = "http://127.0.0.1:\{port}\{path}"
  let answered = @async.with_timeout_opt(seconds * 1000, () => {
    let (_, answer) = match body {
      Some(body) => @http.post_json(url, body)
      None => @http.request_text(verb, url, "")
    }
    answer.json()
  }) catch {
    error if @async.is_being_cancelled() => raise error
    error => return Err("did not answer `\{path}`: \{error}")
  }
  match answered {
    Some(json) => Ok(json)
    None => Err("did not answer `\{path}` within \{seconds}s")
  }
}

///|
/// Opens the provider session of a scene run on the provider at `port`,
/// once it serves the profile: the session, or why there is none, as a
/// `setup-failed` run tells it.
async fn open_scene(port : Int32) -> Result[@core.SceneSession, String] {
  let refused = (why : String) => Err(@core.provider_refused(port, why))
  let status = match provider(port, "/status") {
    Ok({ "value": status, .. }) => status
    Ok(_) => return refused("answered `/status` with no value")
    Err(why) => return refused(why)
  }
  if @core.provider_status(status) is Err(why) {
    return refused(why)
  }
  match provider(port, "/session", body=@core.scene_session_request()) {
    Ok(answer) =>
      @core.scene_session(answer, port).map_err(why => {
        @core.provider_refused(port, why)
      })
    Err(why) => refused(why)
  }
}

///|
/// Deletes the provider session `scene`, while its provider still runs;
/// what it answers changes nothing: its group is stopped next.
async fn close_scene(scene : @core.SceneSession) -> Unit {
  ignore(provider(scene.port, "/session/\{scene.id}", verb=Delete, seconds=5))
}
