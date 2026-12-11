// Reads the text out of a PDF someone typed, e.g. a family recipe written in
// Word and saved as PDF. Scans have no text to read: the app suggests
// screenshots for those. The PDF lives only in this request's memory.

// An exact version, like supabase-js in ../_shared/server.ts. unpdf reads files that
// members upload, so its fixes matter: look for new releases now and then.
import { extractText, getDocumentProxy } from "npm:unpdf@1.9.1";
import { Fail } from "../_shared/server.ts";
import { MAX_TEXT_CHARS } from "./input.ts";

/** Fewer readable characters than this: a scan, or an empty page. */
const MIN_TEXT_CHARS = 20;

/**
 * A recipe is a page or two. Longer documents are refused before their pages
 * are read: parsing hundreds of pages would run past the function's limits.
 */
export const MAX_PDF_PAGES = 20;

/** The text of every page, in order, with whitespace tidied. */
export async function pdfText(bytes: Uint8Array): Promise<string> {
  let pages: string[];
  try {
    // pdf.js may take ownership of the buffer: hand it a copy.
    const doc = await getDocumentProxy(bytes.slice());
    if (doc.numPages > MAX_PDF_PAGES) {
      throw new Fail(413, "too_large", "This PDF has too many pages for one recipe.");
    }
    ({ text: pages } = await extractText(doc, { mergePages: false }));
  } catch (e) {
    if (e instanceof Fail) throw e;
    // Broken, encrypted or not a PDF at all.
    throw new Fail(400, "cant_read", "Could not read this PDF.");
  }

  const text = pages
    .map((page) =>
      page
        .split("\n")
        .map((line) => line.replace(/[ \t ]+/g, " ").trim())
        .join("\n")
        .replace(/\n{3,}/g, "\n\n")
        .trim()
    )
    .filter((page) => page.length > 0)
    .join("\n\n");

  if (text.replace(/\s/g, "").length < MIN_TEXT_CHARS) {
    throw new Fail(422, "no_text", "This PDF has no text in it (a scan?).");
  }
  if (text.length > MAX_TEXT_CHARS) throw new Fail(413, "too_large", "This PDF has too much text.");
  return text;
}
