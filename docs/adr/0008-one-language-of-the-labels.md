# The ledger says the one language its labels are in

The owner agreed (2026-12-09) that a product's flow file records the language of its labels, one only, and that the labels are written in the first language the owner reads in: 「用用户设置查看的第一个语言……如果都没有的话，用英文」. lightbox reads it as `language` in lightbox.flows.json. The worker who brought it to trot-cli decided the rest, for the owner.

- **One language for the whole ledger**: qa/flows/labels.json holds it, `lightbox flows --language` sets it and writes the flow file in one go, and every later `lightbox flows` writes it again. A ledger without one is whole, and writes none.
- **An import takes the file's language**: `flow import` keeps it as the ledger's, and refuses a file in another language than the flows the ledger has.
- **An import names any title**: a title with no letter a-z or digit, or whose letters make a name an earlier flow has, is named by its place in the file, `flow-3`; labels in Chinese could not be imported otherwise.

trot-cli translates nothing, and does not read which language the owner chose: lightbox says when the two differ.

## Considered Options

- A `language` in each flow.json: the same fact once per flow, and a ledger in two languages could be written.
- A command that only sets it: the flow file is stale until a second one runs, and `check` red.

Undo: an ADR superseding this one; `check` reads a ledger without labels.json as before.
