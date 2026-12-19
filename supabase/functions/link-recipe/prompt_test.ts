import { assert, assertStringIncludes } from "jsr:@std/assert@1";
import { FAMILY_PROMPT, SYSTEM_PROMPT } from "./prompt.ts";

Deno.test("web imports convert imperial units to metric, original in brackets", () => {
  for (const unit of ["cup", "oz", "lb", "°F", "stick"]) assertStringIncludes(SYSTEM_PROMPT, unit);
  assertStringIncludes(SYSTEM_PROMPT, "120 g (1 cup)");
  assertStringIncludes(SYSTEM_PROMPT, "180 °C (350 °F)");
  assert(!SYSTEM_PROMPT.includes("quantities and units as written"));
});

Deno.test("brackets only after a conversion: metric and °C stay as written", () => {
  assertStringIncludes(SYSTEM_PROMPT, "Only when you converted");
  assertStringIncludes(SYSTEM_PROMPT, `"90 g zucchero", never "90 g (90 g) zucchero"`);
  assertStringIncludes(SYSTEM_PROMPT, `"170 °C", never "170 °C (170 °F)"`);
});

Deno.test("a family document keeps the writer's units", () => {
  assertStringIncludes(FAMILY_PROMPT, "with quantities and units");
  assert(!FAMILY_PROMPT.includes("120 g (1 cup)"));
});
