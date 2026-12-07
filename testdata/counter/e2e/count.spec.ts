import { test, expect } from '@playwright/test';

const picture = async (driver, step: string) =>
  test.info().attach(step, { body: Buffer.from(await driver.takeScreenshot(), 'base64'), contentType: 'image/png' });

test('[finding:price-shown] the price is the server\'s', async ({ driver }) => {
  await expect.poll(() => driver.$('~price').getText()).toBe('A mug is $10');
  await picture(driver, '[step:Open the counter]');
});

test('[finding:add-counts] each mug is counted, and emptied', async ({ driver }) => {
  await driver.$('~add').click();
  await driver.$('~add').click();
  await expect.poll(() => driver.$('~count').getText()).toBe('2');
  await picture(driver, '[step:Add two mugs]');
  await driver.$('-ios predicate string:type == "XCUIElementTypeButton" AND label == "Empty the cart"').click();
  await expect.poll(() => driver.$('~count').getText()).toBe('0');
});
