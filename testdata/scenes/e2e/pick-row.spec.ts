// Recorded by trot-cli from a Moonlight trace (`trot-cli explore --help`):
// record it again rather than edit it. Each control is found by its
// semantic ID, anew for each input, wherever it is and whatever its label;
// the expectations are the state the trace observed after the last input.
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

test("[finding:invoice-picked] Pick an invoice ends as recorded", async ({ driver }) => {
  addExtensionCommands(driver);
  await driver.moonlightSelect("moonlight.conformance", {"locale":"en","width":390,"height":844,"appearance":"light"});
  await driver.elementClick(await control(driver, "row:7"));
  await picture(driver, "[step:Picked an invoice]");
  const seen = await driver.moonlightInspect();
  expect(state(seen, "row:7")).toEqual([{"traits":["row","selected"]}]);
});
