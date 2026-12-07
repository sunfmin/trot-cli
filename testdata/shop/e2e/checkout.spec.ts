import { test, expect } from '@playwright/test';

test('[finding:cart-total] the total follows the quantity', async ({ page }) => {
  await page.goto('/');
  await test.info().attach('[step:Open the shop]', { body: await page.screenshot(), contentType: 'image/png' });
  await page.getByRole('button', { name: 'Add' }).click();
  await page.getByRole('button', { name: 'Add' }).click();
  await test.info().attach('[step:Add two mugs]', { body: await page.screenshot(), contentType: 'image/png' });
  await expect(page.locator('#count')).toHaveText('2');
  await expect(page.locator('#total')).toHaveText('$20', { timeout: 1000 });
});
