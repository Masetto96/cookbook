import { assertEquals, assertRejects, assertStringIncludes } from "jsr:@std/assert@1";
import { Fail } from "../_shared/server.ts";
import { readLink } from "./link.ts";

const fixture = (name: string) => Deno.readTextFileSync(new URL(`./fixtures/${name}`, import.meta.url));
const html = (body: string) => new Response(body, { headers: { "content-type": "text/html" } });
const publicDns = () => Promise.resolve(["151.101.1.1"]);

function fetchFrom(routes: Record<string, () => Response>): typeof fetch {
  return ((input: string | URL | Request) => {
    const route = routes[String(input instanceof Request ? input.url : input)];
    return Promise.resolve(route ? route() : new Response("", { status: 404 }));
  }) as typeof fetch;
}

Deno.test("readLink credits the page a short link leads to", async () => {
  const fetch = fetchFrom({
    "https://bit.ly/abc": () => new Response(null, { status: 301, headers: { location: "https://www.blog.it/torta" } }),
    "https://www.blog.it/torta": () => html(fixture("jsonld_plain.html")),
  });
  const out = await readLink(new URL("https://bit.ly/abc"), { fetch, resolve: publicDns });
  assertEquals(out.sourceUrl.href, "https://www.blog.it/torta");
  assertStringIncludes(out.text, "Title: Torta di mele & cannella");
});

Deno.test("readLink: an Instagram post gives its caption", async () => {
  const fetch = fetchFrom({ "https://www.instagram.com/p/abc/": () => html(fixture("instagram_post.html")) });
  const out = await readLink(new URL("https://www.instagram.com/p/abc/"), { fetch, resolve: publicDns });
  assertStringIncludes(out.text, "250 g farina");
});

Deno.test("readLink: an Instagram login wall can't be read", async () => {
  const fetch = fetchFrom({ "https://www.instagram.com/p/abc/": () => html(fixture("instagram_login.html")) });
  const e = await assertRejects(() => readLink(new URL("https://www.instagram.com/p/abc/"), { fetch, resolve: publicDns }), Fail);
  assertEquals((e as Fail).code, "cant_read");
});

Deno.test("readLink: a page without a recipe or much text can't be read", async () => {
  const fetch = fetchFrom({ "https://x.it/": () => html("<p>Just a short page.</p>") });
  const e = await assertRejects(() => readLink(new URL("https://x.it/"), { fetch, resolve: publicDns }), Fail);
  assertEquals((e as Fail).code, "cant_read");
});
