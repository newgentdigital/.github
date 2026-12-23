import { expect, test } from "bun:test";

import { greet } from "./index";

test("greets", () => {
  expect(greet("CI")).toBe("Hello, CI");
});
