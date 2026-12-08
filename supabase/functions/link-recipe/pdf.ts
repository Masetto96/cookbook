// Reads the text out of a PDF someone typed, e.g. a family recipe written in
// Word and saved as PDF. Scans have no text to read: the app suggests
// screenshots for those. The PDF lives only in this request's memory.

import { extractText, getDocumentProxy } from "npm:unpdf@1";
import { Fail } from "../_shared/server.ts";
import { MAX_TEXT_CHARS } from "./input.ts";

/** Fewer readable characters than this: a scan, or an empty page. */
const MIN_TEXT_CHARS = 20;

/** The text of every page, in order, with whitespace tidied. */
export async function pdfText(bytes: Uint8Array): Promise<string> {
  let pages: string[];
  try {
    // pdf.js may take ownership of the buffer: hand it a copy.
    const doc = await getDocumentProxy(bytes.slice());
    ({ text: pages } = await extractText(doc, { mergePages: false }));
  } catch {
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
