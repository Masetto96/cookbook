import { assert, assertStringIncludes } from "jsr:@std/assert@1";
import { FAMILY_PROMPT, SYSTEM_PROMPT } from "./prompt.ts";

Deno.test("web imports convert imperial units to metric, original in brackets", () => {
  for (const unit of ["cup", "oz", "lb", "°F", "stick"]) assertStringIncludes(SYSTEM_PROMPT, unit);
  assertStringIncludes(SYSTEM_PROMPT, "120 g (1 cup)");
  assertStringIncludes(SYSTEM_PROMPT, "180 °C (350 °F)");
  assert(!SYSTEM_PROMPT.includes("quantities and units as written"));
});

Deno.test("a family document keeps the writer's units", () => {
  assertStringIncludes(FAMILY_PROMPT, "with quantities and units");
  assert(!FAMILY_PROMPT.includes("120 g (1 cup)"));
});
