import { test, expect } from '@playwright/test';

test('[finding:cart-total] the total follows the quantity', async ({ page }) => {
  await page.goto('/');
  await page.getByRole('button', { name: 'Add' }).click();
  await page.getByRole('button', { name: 'Add' }).click();
  await expect(page.locator('#count')).toHaveText('2');
  await expect(page.locator('#total')).toHaveText('$20', { timeout: 1000 });
});
