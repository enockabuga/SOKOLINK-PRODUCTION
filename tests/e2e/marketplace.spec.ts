import { expect, test } from '@playwright/test';

test.beforeEach(async ({ page }) => {
  await page.goto('/');
});

test('loads the public SokoLink sign-in shell', async ({ page }) => {
  await expect(page).toHaveTitle(/SokoLink/);
  await expect(page.getByText('SokoLink.', { exact: false }).first()).toBeVisible();
  await expect(page.getByRole('heading', { name: 'Sign in to SokoLink' })).toBeVisible();
  await expect(page.getByRole('button', { name: 'Create customer account' })).toBeVisible();
});

test('switches from English to Kiswahili and persists it', async ({ page }) => {
  await page.getByLabel('Language').selectOption('sw');
  await expect(page.getByText('Jiji lako. Limefikishwa.')).toBeVisible();
  await expect(page.getByRole('heading', { name: 'Ingia kwenye SokoLink' })).toBeVisible();
  await expect(page.evaluate(() => localStorage.getItem('sokolink_language'))).resolves.toBe('sw');
});

test('does not create horizontal overflow on mobile', async ({ page }) => {
  const dimensions = await page.evaluate(() => ({
    scrollWidth: document.documentElement.scrollWidth,
    clientWidth: document.documentElement.clientWidth,
  }));
  expect(dimensions.scrollWidth).toBeLessThanOrEqual(dimensions.clientWidth);
});
