// Fetches a recipe page for link-recipe, safely: http/https only, never a
// private or local address (checked again on every redirect), a few
// redirects at most, a time limit, HTML only, and at most 2 MB read.
//
// Known limit: the name is looked up here and again by fetch, so a DNS
// server that changes its answer in between (rebinding) is not caught.
// Wildcard-DNS names are refused outright (url.ts), and the Edge runtime
// has no private network of ours to reach.

import { Fail } from "../_shared/server.ts";
import { isBlockedHostName, isPrivateAddress, parseLink } from "./url.ts";

export const MAX_PAGE_BYTES = 2 * 1024 * 1024;
export const MAX_REDIRECTS = 3;
export const FETCH_TIMEOUT_MS = 10_000;

// Generic on purpose: no names, emails or project details.
const USER_AGENT = "Mozilla/5.0 (compatible; CookbookImport/1.0)";

/** A host's addresses, or null when this runtime can't look names up. */
export type Resolver = (host: string) => Promise<string[] | null>;

/**
 * Looks [host] up with Deno.resolveDns. If the runtime refuses DNS lookups
 * (not every Edge runtime allows them) both lookups fail and this returns
 * null: then only the host-name checks protect us, plus the platform's own
 * network isolation. A name that doesn't exist also ends here; the fetch
 * then fails by itself.
 */
export const resolveWithDeno: Resolver = async (host) => {
  const lookups = await Promise.allSettled([
    Deno.resolveDns(host, "A"),
    Deno.resolveDns(host, "AAAA"),
  ]);
  const found = lookups.flatMap((r) => (r.status === "fulfilled" ? r.value : []));
  return lookups.every((r) => r.status === "rejected") ? null : found;
};

export interface FetchDeps {
  fetch?: typeof fetch;
  resolve?: Resolver;
}

async function checkHost(url: URL, resolve: Resolver, code: string): Promise<void> {
  const refuse = () => new Fail(code === "bad_link" ? 400 : 422, code, "That link can't be opened.");
  if (isBlockedHostName(url.hostname)) throw refuse();
  // IP literals were fully checked by isBlockedHostName.
  if (/^[\d.]+$/.test(url.hostname) || url.hostname.startsWith("[")) return;
  const addresses = await resolve(url.hostname);
  if (addresses?.some(isPrivateAddress)) throw refuse();
}

/** The page's declared charset (header, then <meta>), if TextDecoder knows it. */
function pickDecoder(contentType: string, head: Uint8Array): TextDecoder {
  const sniff = new TextDecoder("latin1").decode(head.subarray(0, 2048));
  const label = /charset\s*=\s*["']?([\w-]+)/i.exec(contentType)?.[1] ??
    /<meta[^>]+charset\s*=\s*["']?([\w-]+)/i.exec(sniff)?.[1];
  try {
    return new TextDecoder(label ?? "utf-8");
  } catch {
    return new TextDecoder("utf-8");
  }
}

async function readCapped(res: Response): Promise<string> {
  if (!res.body) return "";
  const reader = res.body.getReader();
  const chunks: Uint8Array[] = [];
  let total = 0;
  try {
    while (total < MAX_PAGE_BYTES) {
      const { done, value } = await reader.read();
      if (done) break;
      const room = MAX_PAGE_BYTES - total;
      const part = value.length > room ? value.subarray(0, room) : value;
      chunks.push(part);
      total += part.length;
    }
  } finally {
    await reader.cancel().catch(() => {});
  }
  const bytes = new Uint8Array(total);
  let at = 0;
  for (const c of chunks) {
    bytes.set(c, at);
    at += c.length;
  }
  return pickDecoder(res.headers.get("content-type") ?? "", bytes).decode(bytes);
}

const cantRead = () => new Fail(422, "cant_read", "Couldn't open this page.");

/** The page's HTML and where it ended up after redirects. */
export async function fetchHtml(start: URL, deps: FetchDeps = {}): Promise<{ html: string; finalUrl: URL }> {
  const doFetch = deps.fetch ?? fetch;
  const resolve = deps.resolve ?? resolveWithDeno;
  const signal = AbortSignal.timeout(FETCH_TIMEOUT_MS);

  let url = start;
  for (let hop = 0; hop <= MAX_REDIRECTS; hop++) {
    await checkHost(url, resolve, hop === 0 ? "bad_link" : "cant_read");
    let res: Response;
    try {
      res = await doFetch(url.href, {
        redirect: "manual",
        signal,
        headers: { "User-Agent": USER_AGENT, Accept: "text/html,application/xhtml+xml" },
      });
    } catch {
      throw cantRead();
    }

    if ([301, 302, 303, 307, 308].includes(res.status)) {
      await res.body?.cancel();
      let next: URL | null = null;
      try {
        next = parseLink(new URL(res.headers.get("location") ?? "", url).href);
      } catch {
        // an unparseable Location: treated like any page we can't read
      }
      if (!next) throw cantRead();
      url = next;
      continue;
    }

    const type = (res.headers.get("content-type") ?? "").split(";")[0].trim().toLowerCase();
    if (!res.ok || (type !== "text/html" && type !== "application/xhtml+xml")) {
      await res.body?.cancel();
      throw cantRead();
    }
    try {
      return { html: await readCapped(res), finalUrl: url };
    } catch {
      throw cantRead();
    }
  }
  throw cantRead(); // too many redirects
}
