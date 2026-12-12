// DeepL calls. Never echoes DeepL's answer in an error, never logs texts.

import { Fail } from "../_shared/server.ts";
import type { Lang } from "./texts.ts";

const MAX_PER_REQUEST = 50;
const TIMEOUT_MS = 30_000;

export function deeplUrl(key: string): string {
  return key.endsWith(":fx") ? "https://api-free.deepl.com/v2/translate" : "https://api.deepl.com/v2/translate";
}

export function deeplTarget(lang: Lang): string {
  return lang === "en" ? "EN-GB" : lang.toUpperCase();
}

export interface Translated {
  text: string;
  detected: string;
}

const unavailable = () => new Fail(502, "translator_error", "The translator is not available.");

export async function translateTexts(
  key: string,
  texts: string[],
  target: Lang,
  source: Lang | null,
  fetchFn: typeof fetch = fetch,
): Promise<Translated[]> {
  const out: Translated[] = [];
  for (let i = 0; i < texts.length; i += MAX_PER_REQUEST) {
    const batch = texts.slice(i, i + MAX_PER_REQUEST);
    const body: Record<string, unknown> = {
      text: batch,
      target_lang: deeplTarget(target),
      formality: "prefer_less",
    };
    if (source) body.source_lang = source.toUpperCase();
    let res: Response;
    try {
      res = await fetchFn(deeplUrl(key), {
        method: "POST",
        headers: { Authorization: `DeepL-Auth-Key ${key}`, "Content-Type": "application/json" },
        body: JSON.stringify(body),
        signal: AbortSignal.timeout(TIMEOUT_MS),
      });
    } catch {
      throw unavailable();
    }
    if (res.status === 456) throw new Fail(503, "quota_exceeded", "The translation quota is used up.");
    if (!res.ok) throw unavailable();
    let translations: unknown;
    try {
      translations = (await res.json()).translations;
    } catch {
      throw unavailable();
    }
    if (!Array.isArray(translations) || translations.length !== batch.length) throw unavailable();
    for (const t of translations) {
      if (typeof t?.text !== "string") throw unavailable();
      out.push({ text: t.text, detected: String(t.detected_source_language ?? "") });
    }
  }
  return out;
}
