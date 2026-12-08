// What the app sends to link-recipe: a link, pasted text (plus the link as
// its source), or 1–3 screenshots (plus the link). Checks the limits.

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
const IMAGE_TYPES = new Set(["image/png", "image/jpeg", "image/webp"]);

export interface Image {
  mime: string;
  bytes: Uint8Array;
}

export interface Input {
  kind: "link" | "text" | "images";
  /** The link to read (kind "link") or to credit as the source; null if none. */
  url: URL | null;
  text: string;
  images: Image[];
}

const optionalLink = (v: unknown) => (typeof v === "string" ? parseLink(v) : null);

export async function readInput(req: Request): Promise<Input> {
  const type = (req.headers.get("content-type") ?? "").toLowerCase();

  if (type.includes("multipart/form-data")) {
    // Cheap early refusal before buffering (multipart adds a little).
    const declared = Number(req.headers.get("content-length") ?? "0");
    if (declared > MAX_TOTAL_IMAGE_BYTES + 64 * 1024) {
      throw new Fail(413, "too_large", "Too many or too big screenshots.");
    }
    let form: FormData;
    try {
      form = await req.formData();
    } catch {
      throw new Fail(400, "cant_read", "Could not read the upload.");
    }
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
    return { kind: "images", url: optionalLink(form.get("url")), text: "", images };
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
    return { kind: "text", url: optionalLink(body.url), text, images: [] };
  }

  const url = optionalLink(body.url);
  if (!url) throw new Fail(400, "bad_link", "That doesn't look like a link.");
  return { kind: "link", url, text: "", images: [] };
}
