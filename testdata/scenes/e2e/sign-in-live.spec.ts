// Recorded by trot-cli from a Moonlight recording (`trot-cli explore --help`):
// record it again rather than edit it. Each control is found by its
// semantic ID, anew for each input, wherever it is and whatever its label;
// each step expects the outcome Moonlight recorded of it: the controls whose
// value or traits changed, the one typed into among them, and the one focused.
import { test, expect } from '@playwright/test';
import { profile, addExtensionCommands, ELEMENT_KEY } from 'moonlight-protocol/conformance/profile.mjs';

const control = async (driver, id: string) => {
  const found = await driver.findElement(profile.locatorStrategies[0].name, id);
  if (!found?.[ELEMENT_KEY]) throw new Error(`no control carries the semantic ID ${id}: ${found?.message ?? JSON.stringify(found)}`);
  return found[ELEMENT_KEY];
};
const state = (inspection, id: string) => inspection.controls
  .filter((c) => c.semanticId === id)
  .map((c) => ({ ...(c.value === undefined ? {} : { value: c.value }), traits: [...c.traits].sort() }));
const picture = async (driver, step: string) =>
  test.info().attach(step, { body: Buffer.from(await driver.takeScreenshot(), 'base64'), contentType: 'image/png' });

const recordedIds = {};
const offered = async (driver, scenario: string, recorded) => {
  const listed = (await driver.moonlightListScenarios()).scenarios.find((s) => s.id === scenario);
  const fit = (listed?.variants ?? []).filter((v) => Object.keys(recorded).every((k) => JSON.stringify(v[k]) === JSON.stringify(recorded[k])));
  const bound = driver.capabilities['moonlight:target'];
  const id = recordedIds[bound ? `${bound.platform}/${bound.deviceFamily}` : 'unbound'];
  const variant = fit.length > 1 && id ? fit.find((v) => v.id === id) : fit[0];
  if (!variant) throw new Error(`the session offers ${scenario} in no variant of ${JSON.stringify({ ...recorded, id })}: ${JSON.stringify(listed?.variants ?? [])}`);
  return variant;
};
const observed = (inspection) => {
  const seen = new Map();
  for (const c of inspection.controls) {
    if (typeof c.semanticId !== 'string') continue;
    const traits = (c.traits ?? []).filter((t) => t !== 'focused').map((t) => JSON.stringify(t)).join(',');
    const value = c.value === undefined ? '' : JSON.stringify(c.value);
    seen.set(c.semanticId, (seen.get(c.semanticId) ?? '') + value + traits + ';');
  }
  return seen;
};
const outcome = (before, after, kind: string, id: string) => {
  const was = observed(before), now = observed(after);
  const changed = [...now.keys()]
    .filter((k) => was.get(k) !== now.get(k) || (k === id && (kind === 'type' || kind === 'clear')))
    .sort();
  const focused = after.controls
    .filter((c) => typeof c.semanticId === 'string' && (c.traits ?? []).includes('focused'))
    .map((c) => c.semanticId);
  return focused.length === 0 ? { changed } : { changed, focus: focused[focused.length - 1] };
};

test("[finding:as-recorded] Sign in, as recorded live: each step ends as recorded", async ({ driver }) => {
  addExtensionCommands(driver);
  await driver.moonlightSelect("moonlight.conformance", await offered(driver, "moonlight.conformance", {"locale":"en","appearance":"light"}));
  let before;
  before = await driver.moonlightInspect();
  await driver.elementSendKeys(await control(driver, "name"), "Ada");
  await picture(driver, "[step:1. type name]");
  expect(outcome(before, await driver.moonlightInspect(), "type", "name")).toEqual({"changed":["name"],"focus":"name"});
  before = await driver.moonlightInspect();
  await driver.elementSendKeys(await control(driver, "secret"), "fixture-password");
  await picture(driver, "[step:2. type secret]");
  expect(outcome(before, await driver.moonlightInspect(), "type", "secret")).toEqual({"changed":["secret"],"focus":"secret"});
  before = await driver.moonlightInspect();
  await driver.elementClick(await control(driver, "submit"));
  await picture(driver, "[step:3. click submit]");
  expect(outcome(before, await driver.moonlightInspect(), "click", "submit")).toEqual({"changed":["status","submit"],"focus":"secret"});
});
