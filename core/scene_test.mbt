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
    Ok({
      id: "s1",
      port: 7,
      capabilities: caps.stringify(),
      target: None,
      runtime: None,
    }),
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

///|
let ios : @ledger.Target = { platform: "ios", device_family: "iphone", }

///|
let iphone : Json = {
  "platform": "ios",
  "deviceFamily": "iphone",
  "environment": "device",
  "osVersion": "26.2",
}

///|
test "a flow bound to a target asks for the binding profile and the target" {
  assert_eq(@core.scene_session_request(Some(ios)), {
    "capabilities": {
      "alwaysMatch": {
        "moonlight:profile": "1.2",
        "moonlight:target": { "platform": "ios", "deviceFamily": "iphone" },
      },
      "firstMatch": [{}],
    },
  })
  assert_eq(@core.scene_session_request(None), {
    "capabilities": {
      "alwaysMatch": { "moonlight:profile": "1" },
      "firstMatch": [{}],
    },
  })
}

///|
test "a bound flow takes a provider that binds and has a host of its target" {
  let status = (profiles : Json, runtimes : Json) => {
    @core.provider_status(
      {
        "ready": true,
        "moonlight:profiles": profiles,
        "moonlight:runtimes": runtimes,
      },
      target=ios,
    )
  }
  assert_eq(status(["1.2"], [iphone]), Ok(()))
  assert_eq(status(["1.10"], [iphone]), Ok(()))
  assert_eq(
    status(["1.1"], [iphone]),
    Err(
      "serves the profile `1.1`, from before a session could be bound to a host",
    ),
  )
  let simulator : Json = {
    "platform": "ios",
    "deviceFamily": "iphone",
    "environment": "simulator",
    "osVersion": "26.2",
  }
  assert_eq(
    status(["1.2"], [simulator]),
    Err(
      "has no runtime that serves `ios/iphone`; it has ios on iphone (simulator, 26.2)",
    ),
  )
  assert_eq(
    @core.provider_status(
      { "ready": true, "moonlight:profiles": ["1.2"] },
      target=ios,
    ),
    Err("answered a Status without `moonlight:runtimes`"),
  )
}

///|
test "a bound session is taken when the provider answered its target and a host of it" {
  let opened = (caps : Json) => {
    @core.scene_session(
      { "value": { "sessionId": "s1", "capabilities": caps } },
      7,
    )
  }
  guard opened({
      "moonlight:target": { "platform": "ios", "deviceFamily": "iphone" },
      "moonlight:runtime": iphone,
    })
    is Ok(session) else {
    fail("no session")
  }
  assert_eq(session.serves(Some(ios)), Ok(()))
  assert_eq(session.serves(None), Ok(()))
  assert_eq(
    session.bound("f").map(b => b.stringify()),
    Some(
      "{\"target\":{\"platform\":\"ios\",\"deviceFamily\":\"iphone\"},\"runtime\":{\"platform\":\"ios\",\"deviceFamily\":\"iphone\",\"environment\":\"device\",\"osVersion\":\"26.2\"},\"file\":\"f\"}",
    ),
  )
  guard opened({ "moonlight:runtime": iphone }) is Ok(untargeted) else {
    fail("no session")
  }
  assert_eq(
    untargeted.serves(Some(ios)),
    Err("bound the session to the target none, not `ios/iphone`"),
  )
  assert_eq(untargeted.bound("f"), None)
  guard opened({
      "moonlight:target": { "platform": "ios", "deviceFamily": "iphone" },
      "moonlight:runtime": {
        "platform": "ios",
        "deviceFamily": "mac",
        "environment": "compatibility",
        "osVersion": "26.2",
      },
    })
    is Ok(on_a_mac) else {
    fail("no session")
  }
  assert_eq(
    on_a_mac.serves(Some(ios)),
    Err(
      "bound the session to `ios/iphone` on ios on mac (compatibility, 26.2), a host that does not serve it",
    ),
  )
  assert_eq(
    @core.scene_session(
      {
        "value": {
          "error": "session not created",
          "message": "no runtime here serves ios on iphone",
          "data": {
            "reason": "target-unavailable",
            "runtimes": [
              {
                "platform": "macos",
                "deviceFamily": "mac",
                "environment": "device",
                "osVersion": "26.2",
              },
            ],
          },
        },
      },
      7,
    ),
    Err(
      "refused a session: session not created, no runtime here serves ios on iphone; it has macos on mac (device, 26.2)",
    ),
  )
}

///|
test "a bound flow takes no profile of another major, nor a runtime that is not the profile's" {
  let status = (profiles : Json, runtimes : Json) => {
    @core.provider_status(
      {
        "ready": true,
        "moonlight:profiles": profiles,
        "moonlight:runtimes": runtimes,
      },
      target=ios,
    )
  }
  // 1.0 is served, but only 2.5 is past 1.1: of another major, it binds nothing.
  assert_eq(
    status(["1.0", "2.5"], [iphone]),
    Err(
      "serves the profile `1.0`, `2.5`, from before a session could be bound to a host",
    ),
  )
  // A runtime without its OS version is none.
  let no_os : Json = {
    "platform": "ios",
    "deviceFamily": "iphone",
    "environment": "device",
  }
  assert_eq(
    status(["1.2"], [no_os]),
    Err("has no runtime that serves `ios/iphone`; it lists none"),
  )
}

///|
test "a provider's answered target may carry fields of a later profile" {
  guard @core.scene_session(
      {
        "value": {
          "sessionId": "s1",
          "capabilities": {
            "moonlight:target": {
              "platform": "ios",
              "deviceFamily": "iphone",
              "later": true,
            },
            "moonlight:runtime": iphone,
          },
        },
      },
      7,
    )
    is Ok(session) else {
    fail("no session")
  }
  assert_eq(session.serves(Some(ios)), Ok(()))
}
