// Reads a link for link-recipe: the page's recipe as text for the model, and
// the page it really came from (after redirects, e.g. a short link) to credit.

import { Fail } from "../_shared/server.ts";
import { type FetchDeps, fetchHtml } from "./fetch.ts";
import { extractJsonLdRecipe, htmlToText, instagramCaption, sourceToPrompt } from "./page.ts";
import { isInstagramPost } from "./url.ts";

/** Fewer letters than this on a page without a recipe: nothing to read. */
const MIN_PAGE_LETTERS = 200;

const cantRead = () => new Fail(422, "cant_read", "Couldn't find a recipe to read on this page.");

export async function readLink(url: URL, deps: FetchDeps = {}): Promise<{ text: string; sourceUrl: URL }> {
  const { html, finalUrl } = await fetchHtml(url, deps);
  if (isInstagramPost(url) || isInstagramPost(finalUrl)) {
    const caption = instagramCaption(html);
    if (!caption) throw cantRead();
    return { text: caption, sourceUrl: finalUrl };
  }
  const recipe = extractJsonLdRecipe(html);
  if (recipe) return { text: sourceToPrompt(recipe), sourceUrl: finalUrl };
  const text = htmlToText(html);
  if ((text.match(/\p{L}/gu)?.length ?? 0) < MIN_PAGE_LETTERS) throw cantRead();
  return { text, sourceUrl: finalUrl };
}
