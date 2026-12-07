#!/bin/sh
# qa/up.sh <port> ios <udid>: builds the app, starts its server on the port,
# and launches the app on the simulator against it.
set -eu
port=$1 udid=$3
app=$(mktemp -d)/Counter.app
mkdir "$app"
cp app/Info.plist "$app/"
xcrun --sdk iphonesimulator swiftc -parse-as-library -target arm64-apple-ios18.0-simulator \
  app/Counter.swift -o "$app/Counter"
codesign --force --sign - "$app"
xcrun simctl install "$udid" "$app"
rm -rf "$(dirname "$app")"
xcrun simctl launch "$udid" dev.trot-cli.counter -server "http://127.0.0.1:$port"
exec node server.mjs "$port"
