import { expect, test } from "@playwright/test";

for (const text of ["one", "two"]) {
  test(`renders ${text}`, async ({ page }) => {
    await page.setContent(`<h1>${text}</h1>`);
    await expect(page.getByRole("heading")).toHaveText(text);
  });
}
