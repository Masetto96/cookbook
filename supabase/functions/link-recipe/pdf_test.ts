import { assertEquals, assertRejects, assertStringIncludes } from "jsr:@std/assert@1";
import { Fail } from "../_shared/server.ts";
import { makePdf } from "./fixtures/pdf.ts";
import { MAX_TEXT_CHARS } from "./input.ts";
import { MAX_PDF_PAGES, pdfText } from "./pdf.ts";

async function failCode(p: Promise<unknown>): Promise<string> {
  return ((await assertRejects(() => p, Fail)) as Fail).code;
}

Deno.test("pdfText: the text of a typed recipe, line by line", async () => {
  const text = await pdfText(makePdf([[
    "Torta di mele della nonna",
    "200 g farina",
    "3 mele",
    "Cuocere a 180 gradi per 40 minuti, è pronta quando è dorata.",
  ]]));
  assertStringIncludes(text, "Torta di mele della nonna\n200 g farina\n3 mele");
  assertStringIncludes(text, "è pronta quando è dorata.");
});

Deno.test("pdfText: every page is read, in order", async () => {
  const text = await pdfText(makePdf([["Ingredienti", "2 uova"], ["Procedimento", "Sbattere le uova."]]));
  assertEquals(text.indexOf("2 uova") < text.indexOf("Sbattere le uova."), true);
});

Deno.test("pdfText: a PDF without text (a scan) is no_text", async () => {
  assertEquals(await failCode(pdfText(makePdf([[]]))), "no_text");
  assertEquals(await failCode(pdfText(makePdf([["  "], []]))), "no_text");
});

Deno.test("pdfText: not a PDF is cant_read", async () => {
  assertEquals(await failCode(pdfText(new TextEncoder().encode("%PDF-1.4 but broken"))), "cant_read");
  assertEquals(await failCode(pdfText(new TextEncoder().encode("hello"))), "cant_read");
});

Deno.test("pdfText: more pages than a recipe is too_large, before reading them", async () => {
  const pages = Array.from({ length: MAX_PDF_PAGES + 1 }, (_, i) => [`Pagina ${i + 1} di un libro di ricette`]);
  assertEquals(await failCode(pdfText(makePdf(pages))), "too_large");
  assertStringIncludes(await pdfText(makePdf(pages.slice(0, MAX_PDF_PAGES))), "Pagina 20");
});

Deno.test("pdfText: more text than one recipe is too_large", async () => {
  const line = "1 cucchiaio di zucchero e un pizzico di sale, mescolare bene.";
  const lines = Array.from({ length: Math.ceil(MAX_TEXT_CHARS / line.length) + 5 }, () => line);
  const pages = [];
  for (let i = 0; i < lines.length; i += 50) pages.push(lines.slice(i, i + 50));
  assertEquals(await failCode(pdfText(makePdf(pages))), "too_large");
});
