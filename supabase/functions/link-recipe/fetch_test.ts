import { assertEquals, assertRejects } from "jsr:@std/assert@1";
import { Fail } from "../_shared/server.ts";
import { fetchHtml, MAX_PAGE_BYTES } from "./fetch.ts";

type Route = (url: string) => Response;

/** A fake fetch answering from [routes]; records every URL asked for. */
function fakeFetch(routes: Record<string, Route>) {
  const asked: string[] = [];
  const f = ((input: string | URL | Request) => {
    const url = String(input instanceof Request ? input.url : input);
    asked.push(url);
    const route = routes[url];
    return Promise.resolve(route ? route(url) : new Response("not found", { status: 404 }));
  }) as typeof fetch;
  return { fetch: f, asked };
}

const html = (body: string) => new Response(body, { headers: { "content-type": "text/html; charset=utf-8" } });
const redirect = (to: string) => new Response(null, { status: 302, headers: { location: to } });
const publicDns = () => Promise.resolve(["151.101.1.1"]);

async function failCode(p: Promise<unknown>): Promise<string> {
  const e = await assertRejects(() => p, Fail);
  return (e as Fail).code;
}

Deno.test("fetchHtml returns the HTML of a page", async () => {
  const { fetch } = fakeFetch({ "https://blog.it/r": () => html("<p>ciao</p>") });
  const out = await fetchHtml(new URL("https://blog.it/r"), { fetch, resolve: publicDns });
  assertEquals(out.html, "<p>ciao</p>");
  assertEquals(out.finalUrl.href, "https://blog.it/r");
});

Deno.test("fetchHtml follows a redirect", async () => {
  const { fetch } = fakeFetch({
    "https://blog.it/r": () => redirect("/ricetta"),
    "https://blog.it/ricetta": () => html("ok"),
  });
  const out = await fetchHtml(new URL("https://blog.it/r"), { fetch, resolve: publicDns });
  assertEquals(out.finalUrl.href, "https://blog.it/ricetta");
});

Deno.test("refuses a redirect to a private address", async () => {
  const { fetch, asked } = fakeFetch({ "https://blog.it/r": () => redirect("http://127.0.0.1/admin") });
  assertEquals(await failCode(fetchHtml(new URL("https://blog.it/r"), { fetch, resolve: publicDns })), "cant_read");
  assertEquals(asked, ["https://blog.it/r"]);
});

Deno.test("refuses a redirect to a name resolving to a private address", async () => {
  const { fetch, asked } = fakeFetch({ "https://blog.it/r": () => redirect("https://sneaky.example/") });
  const resolve = (host: string) => Promise.resolve(host === "sneaky.example" ? ["10.0.0.5"] : ["151.101.1.1"]);
  assertEquals(await failCode(fetchHtml(new URL("https://blog.it/r"), { fetch, resolve })), "cant_read");
  assertEquals(asked, ["https://blog.it/r"]);
});

Deno.test("refuses a link whose host resolves to a private address", async () => {
  const { fetch, asked } = fakeFetch({});
  const resolve = () => Promise.resolve(["10.0.0.5"]);
  assertEquals(await failCode(fetchHtml(new URL("https://intra.example/"), { fetch, resolve })), "bad_link");
  assertEquals(asked, []);
});

Deno.test("refuses a local host name without asking DNS", async () => {
  const { fetch } = fakeFetch({});
  const resolve = () => Promise.reject(new Error("must not be called"));
  assertEquals(await failCode(fetchHtml(new URL("http://localhost:54321/"), { fetch, resolve })), "bad_link");
});

Deno.test("refuses non-HTML", async () => {
  const { fetch } = fakeFetch({
    "https://blog.it/r.pdf": () => new Response("%PDF", { headers: { "content-type": "application/pdf" } }),
  });
  assertEquals(await failCode(fetchHtml(new URL("https://blog.it/r.pdf"), { fetch, resolve: publicDns })), "cant_read");
});

Deno.test("refuses an error page", async () => {
  const { fetch } = fakeFetch({});
  assertEquals(await failCode(fetchHtml(new URL("https://blog.it/gone"), { fetch, resolve: publicDns })), "cant_read");
});

Deno.test("stops reading after 2 MB", async () => {
  let cancelled = false;
  let sent = 0;
  const chunk = new TextEncoder().encode("a".repeat(64 * 1024));
  const stream = new ReadableStream<Uint8Array>({
    pull(c) {
      if (sent >= 3 * 1024 * 1024) return c.close();
      sent += chunk.length;
      c.enqueue(chunk);
    },
    cancel() {
      cancelled = true;
    },
  });
  const { fetch } = fakeFetch({
    "https://big.it/": () => new Response(stream, { headers: { "content-type": "text/html" } }),
  });
  const out = await fetchHtml(new URL("https://big.it/"), { fetch, resolve: publicDns });
  assertEquals(MAX_PAGE_BYTES, 2 * 1024 * 1024);
  assertEquals(out.html.length <= MAX_PAGE_BYTES, true);
  assertEquals(out.html.length > MAX_PAGE_BYTES - chunk.length, true);
  assertEquals(cancelled, true);
});

Deno.test("gives up after 3 redirects", async () => {
  const { fetch } = fakeFetch({
    "https://a.it/1": () => redirect("https://a.it/2"),
    "https://a.it/2": () => redirect("https://a.it/3"),
    "https://a.it/3": () => redirect("https://a.it/4"),
    "https://a.it/4": () => redirect("https://a.it/5"),
    "https://a.it/5": () => html("too far"),
  });
  assertEquals(await failCode(fetchHtml(new URL("https://a.it/1"), { fetch, resolve: publicDns })), "cant_read");
});

Deno.test("fetches when the runtime can't resolve names", async () => {
  const { fetch } = fakeFetch({ "https://blog.it/r": () => html("ok") });
  const out = await fetchHtml(new URL("https://blog.it/r"), { fetch, resolve: () => Promise.resolve(null) });
  assertEquals(out.html, "ok");
});

Deno.test("a broken redirect is cant_read, not a crash", async () => {
  const { fetch } = fakeFetch({ "https://blog.it/r": () => redirect("http://") });
  assertEquals(await failCode(fetchHtml(new URL("https://blog.it/r"), { fetch, resolve: publicDns })), "cant_read");
});

const latin1 = (text: string) => Uint8Array.from([...text].map((c) => c.charCodeAt(0)));

Deno.test("decodes the charset the page declares in its header", async () => {
  const { fetch } = fakeFetch({
    "https://old.it/": () =>
      new Response(latin1("<p>Perché è buona</p>"), { headers: { "content-type": "text/html; charset=ISO-8859-1" } }),
  });
  const out = await fetchHtml(new URL("https://old.it/"), { fetch, resolve: publicDns });
  assertEquals(out.html, "<p>Perché è buona</p>");
});

Deno.test("decodes the charset the page declares in a meta tag", async () => {
  const { fetch } = fakeFetch({
    "https://old.it/": () =>
      new Response(latin1('<meta charset="windows-1252"><p>Più sale</p>'), { headers: { "content-type": "text/html" } }),
  });
  const out = await fetchHtml(new URL("https://old.it/"), { fetch, resolve: publicDns });
  assertEquals(out.html.endsWith("<p>Più sale</p>"), true);
});

Deno.test("an unknown charset falls back to UTF-8", async () => {
  const { fetch } = fakeFetch({
    "https://x.it/": () => new Response("<p>ciao</p>", { headers: { "content-type": "text/html; charset=klingon" } }),
  });
  assertEquals((await fetchHtml(new URL("https://x.it/"), { fetch, resolve: publicDns })).html, "<p>ciao</p>");
});
