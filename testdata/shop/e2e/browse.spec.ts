import { test, expect } from '@playwright/test';

test('[finding:title-shown] the shop names itself', async ({ page }) => {
  await page.goto('/');
  await test.info().attach('[step:Open the shop]', { body: await page.screenshot(), contentType: 'image/png' });
  await expect(page.getByRole('heading')).toHaveText('Shop');
});
