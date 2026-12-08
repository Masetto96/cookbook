// What the app sends to link-recipe: a link, pasted text (plus the link as
// its source), 1–3 screenshots (plus the link), or a PDF someone typed (no
// source: a family document isn't credited). Checks the limits.

import { Fail } from "../_shared/server.ts";
import { parseLink } from "./url.ts";

export const MAX_TEXT_CHARS = 20_000;
export const MAX_IMAGES = 3;
/**
 * Screenshots go to the vision model as base64 (a third bigger) in one
 * request, and Groq accepts about 4 MB of images: 3 MB in all. The app
 * shrinks them before sending, so real screenshots are far smaller.
 */
export const MAX_TOTAL_IMAGE_BYTES = 3 * 1024 * 1024;
export const MAX_IMAGE_BYTES = MAX_TOTAL_IMAGE_BYTES;
/** A typed recipe is a few hundred KB; Word PDFs with photos can be more. */
export const MAX_PDF_BYTES = 10 * 1024 * 1024;
const IMAGE_TYPES = new Set(["image/png", "image/jpeg", "image/webp"]);

export interface Image {
  mime: string;
  bytes: Uint8Array;
}

export interface Input {
  kind: "link" | "text" | "images" | "pdf";
  /** The link to read (kind "link") or to credit as the source; null if none. */
  url: URL | null;
  text: string;
  images: Image[];
  /** The PDF's bytes (kind "pdf"), else null. */
  pdf: Uint8Array | null;
}

/** PDF by type, or by name when the browser sends a generic type. */
function looksLikePdf(f: File): boolean {
  const mime = f.type.split(";")[0].trim().toLowerCase();
  if (mime === "application/pdf") return true;
  return (mime === "" || mime === "application/octet-stream") && f.name.toLowerCase().endsWith(".pdf");
}

/** "%PDF-" within the first 1024 bytes, where PDF readers look for it. */
function hasPdfHeader(bytes: Uint8Array): boolean {
  const head = new TextDecoder("latin1").decode(bytes.subarray(0, 1024));
  return head.includes("%PDF-");
}

async function readPdf(form: FormData): Promise<Input> {
  const files = form.getAll("pdf").filter((f): f is File => f instanceof File);
  if (files.length !== 1 || form.has("image")) throw new Fail(400, "cant_read", "Send one PDF.");
  const f = files[0];
  if (f.size > MAX_PDF_BYTES) throw new Fail(413, "too_large", "The PDF is too big.");
  if (f.size === 0 || !looksLikePdf(f)) throw new Fail(400, "cant_read", "That isn't a PDF.");
  const bytes = new Uint8Array(await f.arrayBuffer());
  if (!hasPdfHeader(bytes)) throw new Fail(400, "cant_read", "That isn't a PDF.");
  return { kind: "pdf", url: null, text: "", images: [], pdf: bytes };
}

const optionalLink = (v: unknown) => (typeof v === "string" ? parseLink(v) : null);

export async function readInput(req: Request): Promise<Input> {
  const type = (req.headers.get("content-type") ?? "").toLowerCase();

  if (type.includes("multipart/form-data")) {
    // Cheap early refusal before buffering (multipart adds a little).
    const declared = Number(req.headers.get("content-length") ?? "0");
    if (declared > Math.max(MAX_TOTAL_IMAGE_BYTES, MAX_PDF_BYTES) + 64 * 1024) {
      throw new Fail(413, "too_large", "The upload is too big.");
    }
    let form: FormData;
    try {
      form = await req.formData();
    } catch {
      throw new Fail(400, "cant_read", "Could not read the upload.");
    }
    if (form.has("pdf")) return await readPdf(form);
    const files = form.getAll("image").filter((f): f is File => f instanceof File);
    if (files.length === 0) throw new Fail(400, "cant_read", "No screenshot received.");
    if (files.length > MAX_IMAGES) throw new Fail(413, "too_large", "At most 3 screenshots.");
    if (files.reduce((sum, f) => sum + f.size, 0) > MAX_TOTAL_IMAGE_BYTES) {
      throw new Fail(413, "too_large", "The screenshots are too big together.");
    }
    const images: Image[] = [];
    for (const f of files) {
      if (f.size > MAX_IMAGE_BYTES) throw new Fail(413, "too_large", "A screenshot is too big.");
      const mime = f.type.split(";")[0].trim().toLowerCase();
      if (f.size === 0 || !IMAGE_TYPES.has(mime)) {
        throw new Fail(400, "cant_read", "Screenshots must be PNG, JPEG or WebP images.");
      }
      images.push({ mime, bytes: new Uint8Array(await f.arrayBuffer()) });
    }
    return { kind: "images", url: optionalLink(form.get("url")), text: "", images, pdf: null };
  }

  let body: Record<string, unknown>;
  try {
    const parsed = type.includes("application/json") ? await req.json() : null;
    body = parsed && typeof parsed === "object" ? parsed : {};
  } catch {
    body = {};
  }

  if (typeof body.text === "string") {
    const text = body.text.trim();
    if (!text) throw new Fail(400, "cant_read", "There is no text to read.");
    if (text.length > MAX_TEXT_CHARS) throw new Fail(413, "too_large", "The text is too long.");
    return { kind: "text", url: optionalLink(body.url), text, images: [], pdf: null };
  }

  const url = optionalLink(body.url);
  if (!url) throw new Fail(400, "bad_link", "That doesn't look like a link.");
  return { kind: "link", url, text: "", images: [], pdf: null };
}
