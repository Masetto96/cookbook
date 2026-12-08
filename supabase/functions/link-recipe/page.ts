// Reading a fetched page for link-recipe: the schema.org Recipe most recipe
// sites embed, an Instagram post's caption, or else the page's plain text.
// String parsing only (no DOM), no I/O.

import { truncate } from "../_shared/draft.ts";

/** What a recipe page's structured data says. */
export interface RecipeSource {
  name: string;
  ingredients: string[];
  steps: string[];
  yield: string;
}

const NAMED: Record<string, string> = {
  amp: "&",
  lt: "<",
  gt: ">",
  quot: '"',
  apos: "'",
  nbsp: " ",
  ndash: "–",
  mdash: "—",
  hellip: "…",
  deg: "°",
  rsquo: "’",
  lsquo: "‘",
  rdquo: "”",
  ldquo: "“",
  egrave: "è",
  eacute: "é",
  agrave: "à",
  ograve: "ò",
  ugrave: "ù",
  igrave: "ì",
};

/** Decodes HTML character references (numeric and the common named ones). */
export function decodeEntities(text: string): string {
  return text.replace(/&(#x[0-9a-f]+|#\d+|[a-z]+);/gi, (whole, ref: string) => {
    if (ref[0] === "#") {
      const code = ref[1] === "x" || ref[1] === "X" ? parseInt(ref.slice(2), 16) : parseInt(ref.slice(1), 10);
      return Number.isFinite(code) && code > 0 && code <= 0x10ffff ? String.fromCodePoint(code) : whole;
    }
    return NAMED[ref.toLowerCase()] ?? whole;
  });
}

const BLOCK_TAGS = /<\/?(p|div|li|ul|ol|br|h[1-6]|tr|table|article|section|main|blockquote|dd|dt|figure)\b[^>]*>/gi;

/** Tags out, entities decoded, one line per block, no blank lines. */
function cleanHtml(html: string): string[] {
  const text = decodeEntities(html.replace(BLOCK_TAGS, "\n").replace(/<[^>]*>/g, ""));
  return text.split(/\r?\n/).map((l) => l.replace(/\s+/g, " ").trim()).filter((l) => l.length > 0);
}

const cleanLine = (v: unknown) => (typeof v === "string" ? cleanHtml(v).join(" ") : "");

function isRecipe(node: Record<string, unknown>): boolean {
  const t = node["@type"];
  return t === "Recipe" || (Array.isArray(t) && t.includes("Recipe"));
}

/** Finds the first schema.org Recipe in parsed JSON-LD (arrays, @graph, mainEntity). */
function findRecipe(node: unknown, depth = 0): Record<string, unknown> | null {
  if (depth > 6 || !node || typeof node !== "object") return null;
  if (Array.isArray(node)) {
    for (const n of node) {
      const r = findRecipe(n, depth + 1);
      if (r) return r;
    }
    return null;
  }
  const obj = node as Record<string, unknown>;
  if (isRecipe(obj)) return obj;
  return findRecipe(obj["@graph"], depth + 1) ?? findRecipe(obj.mainEntity, depth + 1);
}

function stepsFrom(value: unknown, depth = 0): string[] {
  if (depth > 4 || value == null) return [];
  if (typeof value === "string") return cleanHtml(value);
  if (Array.isArray(value)) return value.flatMap((v) => stepsFrom(v, depth + 1));
  if (typeof value === "object") {
    const o = value as Record<string, unknown>;
    if (o.itemListElement) return stepsFrom(o.itemListElement, depth + 1); // HowToSection / ItemList
    const text = cleanLine(o.text) || cleanLine(o.name);
    return text ? [text] : [];
  }
  return [];
}

function yieldFrom(value: unknown): string {
  const first = Array.isArray(value) ? value[0] : value;
  if (typeof first === "number") return String(first);
  return cleanLine(first);
}

/** The page's schema.org Recipe, or null if it has none with ingredients or steps. */
export function extractJsonLdRecipe(html: string): RecipeSource | null {
  const blocks = html.matchAll(
    /<script\b[^>]*type\s*=\s*["']?application\/ld\+json["']?[^>]*>([\s\S]*?)<\/script>/gi,
  );
  for (const [, body] of blocks) {
    let parsed: unknown;
    try {
      parsed = JSON.parse(body.trim());
    } catch {
      continue; // broken block: try the next one
    }
    const recipe = findRecipe(parsed);
    if (!recipe) continue;
    const ingredients = (Array.isArray(recipe.recipeIngredient) ? recipe.recipeIngredient : [])
      .map(cleanLine)
      .filter((l) => l.length > 0);
    const steps = stepsFrom(recipe.recipeInstructions);
    if (ingredients.length === 0 && steps.length === 0) continue;
    return { name: cleanLine(recipe.name), ingredients, steps, yield: yieldFrom(recipe.recipeYield) };
  }
  return null;
}

/** The content of a <meta property="…"> tag, attributes in any order. */
function metaContent(html: string, property: string): string | null {
  for (const [tag] of html.matchAll(/<meta\b[^>]*>/gi)) {
    const prop = /\b(?:property|name)\s*=\s*["']([^"']*)["']/i.exec(tag)?.[1];
    if (prop?.toLowerCase() !== property) continue;
    const content = /\bcontent\s*=\s*"([^"]*)"/i.exec(tag)?.[1] ?? /\bcontent\s*=\s*'([^']*)'/i.exec(tag)?.[1];
    if (content != null) return decodeEntities(content);
  }
  return null;
}

/** The quoted text after the first `: "` (Instagram's `… on <date>: "caption"`). */
function quotedAfterColon(text: string): string | null {
  const start = text.indexOf(': "');
  const end = text.lastIndexOf('"');
  if (start < 0 || end <= start + 3) return null;
  const caption = text.slice(start + 3, end).trim();
  return caption.length > 0 ? caption : null;
}

/**
 * An Instagram post's caption from its public page's og: tags, or null when
 * the page has none (login wall, removed post). The description reads
 * `N likes, M comments - user on Date: "caption".`
 */
export function instagramCaption(html: string): string | null {
  const description = metaContent(html, "og:description");
  if (description && description.includes(" - ")) {
    const caption = quotedAfterColon(description.slice(description.indexOf(" - ")));
    if (caption) return caption;
  }
  const title = metaContent(html, "og:title");
  return title ? quotedAfterColon(title) : null;
}

const DROPPED = /<(script|style|noscript|nav|header|footer|aside|form|svg|iframe|template|button|select)\b[\s\S]*?<\/\1\s*>/gi;

/** The page's readable text: no scripts, menus or comments; one line per block. */
export function htmlToText(html: string, max = 20_000): string {
  const body = html.replace(/<!--[\s\S]*?-->/g, "").replace(DROPPED, "\n");
  return truncate(cleanHtml(body).join("\n"), max);
}

/** Structured data written out for the model. */
export function sourceToPrompt(s: RecipeSource): string {
  return [
    `Title: ${s.name}`,
    `Yield: ${s.yield}`,
    "Ingredients:",
    ...s.ingredients.map((i) => `- ${i}`),
    "Method:",
    ...s.steps.map((step, i) => `${i + 1}. ${step}`),
  ].join("\n");
}
