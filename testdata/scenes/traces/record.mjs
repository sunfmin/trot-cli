// node traces/record.mjs: records traces/*.jsonl as Moonlight records a flow,
// with the product's WebdriverIO against the profile's reference provider: each
// `moonlight:scene.action` event as it came over BiDi, then an Inspect of the
// scene as its Classic response. A sensitive input reaches the trace redacted,
// as the provider reports it.
import { writeFileSync } from 'node:fs'
import { remote } from 'webdriverio'
import { startReferenceProvider } from 'moonlight-protocol/conformance/provider.mjs'
import { profile, addExtensionCommands, ELEMENT_KEY } from 'moonlight-protocol/conformance/profile.mjs'

const { url } = await startReferenceProvider()
const scenario = profile.conformanceScenario

async function record(file, variant, walk) {
  const u = new URL(url)
  const b = addExtensionCommands(await remote({
    hostname: u.hostname, port: Number(u.port), path: '/', logLevel: 'silent', connectionRetryCount: 0,
    capabilities: { webSocketUrl: true, 'moonlight:profile': profile.version, 'moonlight:scenario': scenario.id },
  }))
  const lines = []
  b.on('moonlight:scene.action', (params) => lines.push({ type: 'event', method: 'moonlight:scene.action', params }))
  await b.sessionSubscribe({ events: ['moonlight:scene.action'] })
  await b.moonlightSelect(scenario.id, variant)
  const find = async (id) => (await b.findElement('moonlight:semantic-id', id))[ELEMENT_KEY]
  await walk(b, find)
  await new Promise((r) => setTimeout(r, 100))
  lines.push({ value: await b.moonlightInspect() })
  await b.deleteSession()
  writeFileSync(new URL(file, import.meta.url), lines.map((l) => JSON.stringify(l)).join('\n') + '\n')
}

const [en, zh] = scenario.variants

// Signing in, in Chinese.
await record('sign-in-zh.jsonl', zh, async (b, find) => {
  await b.elementSendKeys(await find('name'), 'alice')
  await b.elementSendKeys(await find('secret'), 'fixture-password')
  await b.elementClick(await find('submit'))
})

// Picking an invoice by pointing at its row, where it is in this rendering.
await record('pick-row.jsonl', en, async (b, find) => {
  const { controls } = await b.moonlightInspect()
  const { rect } = controls.find((c) => c.semanticId === 'row:7')
  await b.performActions([{ type: 'pointer', id: 'finger', parameters: { pointerType: 'touch' }, actions: [
    { type: 'pointerMove', x: rect.x + 5, y: rect.y + 5 }, { type: 'pointerDown', button: 0 }, { type: 'pointerUp', button: 0 },
  ] }])
})
process.exit(0)
