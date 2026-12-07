import { test, expect } from '@playwright/test';

test('[finding:title-shown] the shop names itself', async ({ page }) => {
  await page.goto('/');
  await expect(page.getByRole('heading')).toHaveText('Shop');
});
