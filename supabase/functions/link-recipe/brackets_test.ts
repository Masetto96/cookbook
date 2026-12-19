import { assertEquals } from "jsr:@std/assert@1";
import { dropRepeatedBrackets } from "./brackets.ts";

Deno.test("a bracket that repeats the amount goes (nothing was converted)", () => {
  assertEquals(dropRepeatedBrackets("90g (90g) zucchero"), "90g zucchero");
  assertEquals(dropRepeatedBrackets("90 g (90 g) zucchero"), "90 g zucchero");
  assertEquals(dropRepeatedBrackets("1,5 l (1.5 l) brodo"), "1,5 l brodo");
  assertEquals(
    dropRepeatedBrackets("Tostare le mandorle per 6 min a 170 °C (170 °F) in forno."),
    "Tostare le mandorle per 6 min a 170 °C in forno.",
  );
  assertEquals(dropRepeatedBrackets("Inforna a 180°C (180°F)."), "Inforna a 180°C.");
});

Deno.test("a real conversion keeps its original in brackets", () => {
  for (
    const line of [
      "120 g (1 cup) flour",
      "240 ml (1 cup) milk",
      "113 g (1 stick) butter",
      "Bake at 180 °C (350 °F) for 20 minutes.",
      "450 g (1 lb) minced beef",
    ]
  ) assertEquals(dropRepeatedBrackets(line), line);
});

Deno.test("other brackets are left alone", () => {
  for (
    const line of [
      "2 uova (2 grandi)",
      "100 g mandorle (pelate o con buccia)",
      "3 (3) patate",
      "sale q.b.",
    ]
  ) assertEquals(dropRepeatedBrackets(line), line);
});
