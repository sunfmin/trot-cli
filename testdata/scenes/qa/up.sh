#!/bin/sh
# qa/up.sh <port>: the Moonlight Protocol's reference provider on 127.0.0.1 at
# the port, the profile's fixture standing in for an app's provider: its
# conformance scenario is the scene the flows drive.
# trot-cli: several at once
exec node node_modules/moonlight-protocol/conformance/run.mjs --serve "$1"
