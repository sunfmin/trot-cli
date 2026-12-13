# trot-cli

`trot-cli` is a command-line tool whose first reader is an AI agent: it explores a product's flows (web through Playwright, iOS through Appium and XCUITest, scenes through a [Moonlight](https://github.com/sunfmin/moonlight-protocol) provider), records each as a replayable flow with its findings, and replays them before a release, for an AI agent working one issue in one git worktree. It keeps the flows, findings and decisions in the product's repository under `qa/`, and hands its screenshots and the app's flow list to lightbox.

It borrows the concepts of theplant/trot (flows, findings, a ledger, replay) and depends on nothing of it.

## Use

`trot-cli --help` is the manual, and its only copy: it lists every command, and `trot-cli <command> --help` says what one reads, writes and answers. Every command answers one JSON object on stdout; `trot-cli doctor` says whether this machine can run it.

An agent that works with the tool is sent to its help by [the skill](skills/trot-cli/SKILL.md).

## Develop

`./gate.sh` is the definition of "may land": the same for a person and for factorium. How the tool is built is `tide-cli help all`.

Its decisions are in `docs/adr/`, its words in `GLOSSARY.md`.
