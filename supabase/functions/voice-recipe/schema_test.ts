import { assertEquals } from "jsr:@std/assert@1";
import { whisperFileName } from "./schema.ts";

Deno.test("whisperFileName maps MIME types and extensions", () => {
  assertEquals(whisperFileName("audio/webm;codecs=opus", "blob"), "audio.webm");
  assertEquals(whisperFileName("audio/mp4", ""), "audio.m4a");
  assertEquals(whisperFileName("application/octet-stream", "recording.m4a"), "audio.m4a");
  assertEquals(whisperFileName("", "x.opus"), "audio.ogg");
  assertEquals(whisperFileName("audio/wav", "x"), "audio.wav");
  assertEquals(whisperFileName("image/png", "x.png"), null);
  assertEquals(whisperFileName("application/octet-stream", "noext"), null);
});
