import { test, expect } from '@playwright/test';

// A test of each end trot-cli tells apart, on the cart of testdata/shop.
test.beforeEach(({ page }) => page.setContent('<button>Add</button> <span id="total">$10</span>'));

test('passed', async ({ page }) => {
  await expect(page.locator('#total')).toHaveText('$10');
});

test('asserted', async ({ page }) => {
  await expect(page.locator('#total')).toHaveText('$20', { timeout: 1000 });
});

test('broke', async ({ page }) => {
  await page.locator('#pay').click({ timeout: 100 });
});

test('timed out', async ({ page }) => {
  test.setTimeout(1000);
  await page.locator('#pay').click();
});

test.skip('skipped', () => {});

test.describe('the cart', () => {
  test('pictured', async () => {
    test.info().annotations.push({ type: 'note', description: 'a note' });
    await test.info().attach('[step:Open]', { body: 'Open', contentType: 'image/png' });
  });
});
