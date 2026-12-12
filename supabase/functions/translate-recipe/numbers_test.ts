import { assert } from "jsr:@std/assert@1";
import { sameNumbers } from "./numbers.ts";

Deno.test("numbers survive DeepL's usual rewrites", () => {
  assert(sameNumbers("1.5 kg flour", "1,5 kg di farina"));
  assert(sameNumbers("½ cup milk", "1/2 tazza di latte"));
  assert(sameNumbers("1½ cups", "1 1/2 tazze"));
  assert(sameNumbers("bake 20 min at 180 °C", "a 180 °C per 20 min"));
  assert(!sameNumbers("2 eggs", "3 uova"));
  assert(!sameNumbers("200 g, 2 eggs", "200 g di farina"));
  assert(sameNumbers("salt to taste", "sale q.b."));
});
