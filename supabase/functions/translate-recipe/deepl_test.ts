import { assertEquals, assertRejects } from "jsr:@std/assert@1";
import { Fail } from "../_shared/server.ts";
import { deeplTarget, deeplUrl, translateTexts } from "./deepl.ts";

interface Req {
  url: string;
  headers: Headers;
  body: { text: string[]; target_lang: string; formality: string; source_lang?: string };
}

function fake(status = 200) {
  const reqs: Req[] = [];
  const f = (async (url: string | URL | Request, init?: RequestInit) => {
    const body = JSON.parse(String(init?.body));
    reqs.push({ url: String(url), headers: new Headers(init?.headers), body });
    if (status !== 200) return new Response("secret provider body", { status });
    return Response.json({
      translations: body.text.map((t: string) => ({ detected_source_language: "EN", text: `T:${t}` })),
    });
  }) as typeof fetch;
  return { f, reqs };
}

Deno.test("urls and targets", () => {
  assertEquals(deeplUrl("abc:fx"), "https://api-free.deepl.com/v2/translate");
  assertEquals(deeplUrl("abc"), "https://api.deepl.com/v2/translate");
  assertEquals(deeplTarget("en"), "EN-GB");
  assertEquals(deeplTarget("it"), "IT");
});

Deno.test("batches of 50, in order", async () => {
  const { f, reqs } = fake();
  const texts = Array.from({ length: 120 }, (_, i) => `t${i}`);
  const out = await translateTexts("k:fx", texts, "it", null, f);
  assertEquals(reqs.map((r) => r.body.text.length), [50, 50, 20]);
  assertEquals(out.map((o) => o.text), texts.map((t) => `T:${t}`));
  assertEquals(out[0].detected, "EN");
  for (const r of reqs) {
    assertEquals(r.body.formality, "prefer_less");
    assertEquals(r.body.target_lang, "IT");
    assertEquals(r.headers.get("Authorization"), "DeepL-Auth-Key k:fx");
    assertEquals("source_lang" in r.body, false);
  }
});

Deno.test("source language is sent uppercase", async () => {
  const { f, reqs } = fake();
  await translateTexts("k", ["a"], "it", "en", f);
  assertEquals(reqs[0].body.source_lang, "EN");
  assertEquals(reqs[0].url, "https://api.deepl.com/v2/translate");
});

Deno.test("quota and other failures", async () => {
  const q = await assertRejects(() => translateTexts("k", ["a"], "it", null, fake(456).f), Fail);
  assertEquals([q.status, q.code], [503, "quota_exceeded"]);
  const e = await assertRejects(() => translateTexts("k", ["a"], "it", null, fake(500).f), Fail);
  assertEquals([e.status, e.code], [502, "translator_error"]);
  assertEquals(e.message.includes("secret"), false);
});

Deno.test("unreadable or short answer is translator_error", async () => {
  const bad = (() => Promise.resolve(new Response("not json"))) as typeof fetch;
  const e = await assertRejects(() => translateTexts("k", ["a"], "it", null, bad), Fail);
  assertEquals(e.code, "translator_error");
  const short = (() => Promise.resolve(Response.json({ translations: [] }))) as typeof fetch;
  const e2 = await assertRejects(() => translateTexts("k", ["a"], "it", null, short), Fail);
  assertEquals(e2.code, "translator_error");
});

Deno.test("no texts, no request", async () => {
  const { f, reqs } = fake();
  assertEquals(await translateTexts("k", [], "it", null, f), []);
  assertEquals(reqs.length, 0);
});
