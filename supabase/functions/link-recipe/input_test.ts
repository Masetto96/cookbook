import { assertEquals, assertRejects } from "jsr:@std/assert@1";
import { Fail } from "../_shared/server.ts";
import { makePdf } from "./fixtures/pdf.ts";
import { MAX_IMAGE_BYTES, MAX_PDF_BYTES, MAX_TEXT_CHARS, MAX_TOTAL_IMAGE_BYTES, readInput } from "./input.ts";

const post = (body: BodyInit, type?: string) =>
  new Request("https://fn.test/link-recipe", {
    method: "POST",
    body,
    headers: type ? { "content-type": type } : undefined,
  });
const postJson = (body: unknown) => post(JSON.stringify(body), "application/json");

function imageForm(images: File[], url?: string): Request {
  const form = new FormData();
  for (const f of images) form.append("image", f);
  if (url) form.append("url", url);
  return new Request("https://fn.test/link-recipe", { method: "POST", body: form });
}
const png = (size = 10, name = "s.png", type = "image/png") => new File([new Uint8Array(size)], name, { type });

async function failCode(p: Promise<unknown>): Promise<string> {
  return ((await assertRejects(() => p, Fail)) as Fail).code;
}

Deno.test("readInput: a link", async () => {
  const input = await readInput(postJson({ url: "giallozafferano.it/ricetta" }));
  assertEquals(input.kind, "link");
  assertEquals(input.url?.href, "https://giallozafferano.it/ricetta");
});

Deno.test("readInput: a bad link alone is bad_link", async () => {
  assertEquals(await failCode(readInput(postJson({ url: "ftp://x" }))), "bad_link");
  assertEquals(await failCode(readInput(postJson({}))), "bad_link");
});

Deno.test("readInput: pasted text keeps the link as source", async () => {
  const input = await readInput(postJson({ text: "  Biscotti: 250 g farina  ", url: "https://www.instagram.com/p/x/" }));
  assertEquals(input, {
    kind: "text",
    text: "Biscotti: 250 g farina",
    url: new URL("https://www.instagram.com/p/x/"),
    images: [],
    pdf: null,
  });
});

Deno.test("readInput: pasted text with a bad link just has no source", async () => {
  const input = await readInput(postJson({ text: "Biscotti", url: "not a link" }));
  assertEquals(input.url, null);
});

Deno.test("readInput: text limits", async () => {
  assertEquals(await failCode(readInput(postJson({ text: "   " }))), "cant_read");
  assertEquals(await failCode(readInput(postJson({ text: "a".repeat(MAX_TEXT_CHARS + 1) }))), "too_large");
});

Deno.test("readInput: screenshots", async () => {
  const input = await readInput(imageForm([png(), png(20, "b.jpg", "image/jpeg")], "https://www.instagram.com/p/x/"));
  assertEquals(input.kind, "images");
  assertEquals(input.images.map((i) => [i.mime, i.bytes.length]), [["image/png", 10], ["image/jpeg", 20]]);
  assertEquals(input.url?.href, "https://www.instagram.com/p/x/");
});

Deno.test("readInput: screenshot limits", async () => {
  assertEquals(await failCode(readInput(imageForm([png(), png(), png(), png()]))), "too_large");
  assertEquals(await failCode(readInput(imageForm([png(MAX_IMAGE_BYTES + 1)]))), "too_large");
  assertEquals(await failCode(readInput(imageForm([png(10, "x.gif", "image/gif")]))), "cant_read");
  assertEquals(await failCode(readInput(imageForm([png(0)]))), "cant_read");
});

Deno.test("readInput: unreadable bodies", async () => {
  assertEquals(await failCode(readInput(post("{nope", "application/json"))), "bad_link");
  assertEquals(await failCode(readInput(post("hello", "text/plain"))), "bad_link");
});

Deno.test("readInput: screenshots together stay under what the AI provider accepts", async () => {
  // Sent as base64 (a third bigger); Groq takes about 4 MB of images.
  assertEquals(MAX_TOTAL_IMAGE_BYTES * 4 / 3 <= 4 * 1024 * 1024, true);
  assertEquals(MAX_IMAGE_BYTES <= MAX_TOTAL_IMAGE_BYTES, true);
  const half = Math.floor(MAX_TOTAL_IMAGE_BYTES / 2) + 1;
  assertEquals(await failCode(readInput(imageForm([png(half), png(half)]))), "too_large");
  assertEquals((await readInput(imageForm([png(half - 2), png(half - 2)]))).images.length, 2);
});

function pdfForm(pdf: File, extra: Record<string, string | File> = {}): Request {
  const form = new FormData();
  form.append("pdf", pdf);
  for (const [k, v] of Object.entries(extra)) form.append(k, v);
  return new Request("https://fn.test/link-recipe", { method: "POST", body: form });
}
const pdfFile = (bytes: Uint8Array<ArrayBuffer> = makePdf([["Torta"]]), name = "torta.pdf", type = "application/pdf") =>
  new File([bytes], name, { type });

Deno.test("readInput: a PDF, and no source even if a link is sent", async () => {
  const bytes = makePdf([["Torta"]]);
  const input = await readInput(pdfForm(pdfFile(bytes), { url: "https://example.com/x" }));
  assertEquals(input.kind, "pdf");
  assertEquals(input.pdf, bytes);
  assertEquals(input.url, null);
});

Deno.test("readInput: a .pdf with a generic type (some browsers) is accepted", async () => {
  const input = await readInput(pdfForm(pdfFile(undefined, "Torta.PDF", "application/octet-stream")));
  assertEquals(input.kind, "pdf");
  assertEquals((await readInput(pdfForm(pdfFile(undefined, "torta.pdf", "")))).kind, "pdf");
});

Deno.test("readInput: a PDF whose header comes after a few stray bytes is accepted", async () => {
  const bytes = new Uint8Array([0xef, 0xbb, 0xbf, ...makePdf([["Torta"]])]);
  assertEquals((await readInput(pdfForm(pdfFile(bytes)))).kind, "pdf");
});

Deno.test("readInput: PDF limits", async () => {
  const notPdf = new TextEncoder().encode("hello, not a pdf");
  assertEquals(await failCode(readInput(pdfForm(pdfFile(notPdf)))), "cant_read");
  assertEquals(await failCode(readInput(pdfForm(pdfFile(undefined, "torta.docx", "application/msword")))), "cant_read");
  assertEquals(await failCode(readInput(pdfForm(pdfFile(new Uint8Array(0))))), "cant_read");
  const big = new Uint8Array(MAX_PDF_BYTES + 1);
  big.set(new TextEncoder().encode("%PDF-1.4"));
  assertEquals(await failCode(readInput(pdfForm(pdfFile(big)))), "too_large");
});

Deno.test("readInput: a PDF and screenshots together are refused", async () => {
  assertEquals(await failCode(readInput(pdfForm(pdfFile(), { image: png() }))), "cant_read");
});
