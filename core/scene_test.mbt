///|
test "a provider is taken when it is ready and serves the profile's major version" {
  let status = (json : Json) => @core.provider_status(json)
  assert_eq(
    status({ "ready": true, "moonlight:profiles": ["1.0", "2.0"] }),
    Ok(()),
  )
  assert_eq(
    status({ "ready": true, "moonlight:profiles": ["2.0"] }),
    Err("serves the profile `2.0`, not 1"),
  )
  assert_eq(
    status({ "ready": true, "moonlight:profiles": ["10.0"] }),
    Err("serves the profile `10.0`, not 1"),
  )
  assert_eq(
    status({ "ready": false, "moonlight:profiles": ["1.3"] }),
    Err("is not ready"),
  )
  assert_eq(
    status({ "ready": true }),
    Err("answered a Status without `moonlight:profiles`"),
  )
}

///|
test "a provider session is the one New Session answered, or its refusal" {
  let caps : Json = { "moonlight:profile": "1.0" }
  assert_eq(
    @core.scene_session(
      { "value": { "sessionId": "s1", "capabilities": caps } },
      7,
    ),
    Ok({ id: "s1", port: 7, capabilities: caps.stringify(), }),
  )
  assert_eq(
    @core.scene_session(
      {
        "value": {
          "error": "session not created",
          "message": "profile 1 is not served",
        },
      },
      7,
    ),
    Err("refused a session: session not created, profile 1 is not served"),
  )
}
