import { assertEquals, assertStringIncludes } from "jsr:@std/assert@1";
import { extractJsonLdRecipe, htmlToText, instagramCaption, sourceToPrompt } from "./page.ts";

const fixture = (name: string) => Deno.readTextFileSync(new URL(`./fixtures/${name}`, import.meta.url));

Deno.test("extractJsonLdRecipe: plain Recipe, past a broken block, cleaned", () => {
  const r = extractJsonLdRecipe(fixture("jsonld_plain.html"));
  assertEquals(r, {
    name: "Torta di mele & cannella",
    ingredients: ["3 mele", "200 g di farina", "2 uova"],
    steps: ["Sbucciate le mele.", "Mescolate farina e uova.", "Infornate a 180 °C per 40 minuti."],
    yield: "8",
  });
});

Deno.test("extractJsonLdRecipe: @graph, type arrays and HowToSections flattened in order", () => {
  const r = extractJsonLdRecipe(fixture("jsonld_graph.html"));
  assertEquals(r?.name, "Carbonara");
  assertEquals(r?.yield, "4");
  assertEquals(r?.ingredients, ["320 g spaghetti", "150 g guanciale"]);
  assertEquals(r?.steps, ["Rosolate il guanciale.", "Sbattete le uova.", "Scolate la pasta e mescolate."]);
});

Deno.test("extractJsonLdRecipe: null without a recipe", () => {
  assertEquals(extractJsonLdRecipe(fixture("blog_no_jsonld.html")), null);
  assertEquals(
    extractJsonLdRecipe('<script type="application/ld+json">{"@type":"Recipe","name":"Empty"}</script>'),
    null,
  );
});

Deno.test("instagramCaption: the caption without the likes prefix", () => {
  const c = instagramCaption(fixture("instagram_post.html"));
  assertEquals(
    c,
    "Biscotti al burro 🍪\n\nIngredienti:\n250 g farina\n125 g burro\n\nImpastate e cuocete a 180 °C per 12 minuti.",
  );
});

Deno.test("instagramCaption ignores login wall", () => {
  assertEquals(instagramCaption(fixture("instagram_login.html")), null);
  assertEquals(instagramCaption("<html></html>"), null);
});

Deno.test("htmlToText keeps the article, drops scripts, menus and comments", () => {
  const t = htmlToText(fixture("blog_no_jsonld.html"));
  assertStringIncludes(t, "Pasta e ceci");
  assertStringIncludes(t, "200 g pasta\n1 barattolo di ceci");
  assertStringIncludes(t, "Cuocete i ceci con l'aglio, poi aggiungete la pasta.");
  for (const gone of ["BUY NOW", "color:red", "Contatti", "Il mio blog", "newsletter", "commento", "© 2026"]) {
    assertEquals(t.includes(gone), false, gone);
  }
});

Deno.test("htmlToText respects max", () => {
  assertEquals(htmlToText(`<p>${"a".repeat(100)}</p>`, 10).length, 10);
});

Deno.test("sourceToPrompt lists title, yield, ingredients and numbered method", () => {
  assertEquals(
    sourceToPrompt({ name: "Carbonara", yield: "4", ingredients: ["a", "b"], steps: ["x", "y"] }),
    "Title: Carbonara\nYield: 4\nIngredients:\n- a\n- b\nMethod:\n1. x\n2. y",
  );
});
