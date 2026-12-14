import { assertEquals } from "jsr:@std/assert@1";
import type { Provider } from "../_shared/provider.ts";
import { tidyIngredient, transcribe } from "./pipeline.ts";

const provider: Provider = {
  name: "deepinfra",
  baseUrl: "https://provider.test/v1",
  key: "k",
  whisperModel: "whisper-test",
  chatModel: "chat-test",
  visionModel: "vision-test",
};

/** Runs transcribe against a fake provider; returns the form it sent and its answer. */
async function sent(language: "it" | null): Promise<{ form: FormData; text: string }> {
  const realFetch = globalThis.fetch;
  let form = new FormData();
  globalThis.fetch = (_input, init) => {
    form = init?.body as FormData;
    return Promise.resolve(Response.json({ text: "  due passi  " }));
  };
  try {
    const text = await transcribe(new Blob(["audio"]), "audio.wav", provider, language);
    return { form, text };
  } finally {
    globalThis.fetch = realFetch;
  }
}

// With a prompt, Whisper turbo on DeepInfra cut transcripts short at a pause.
Deno.test("transcribe sends the language but never a prompt", async () => {
  const { form, text } = await sent("it");
  assertEquals(form.get("prompt"), null);
  assertEquals(form.get("language"), "it");
  assertEquals(form.get("model"), "whisper-test");
  assertEquals(text, "due passi");
});

Deno.test("transcribe without a language lets Whisper detect it", async () => {
  const { form } = await sent(null);
  assertEquals(form.get("language"), null);
  assertEquals(form.get("prompt"), null);
});

Deno.test("tidyIngredient moves a leading q.b. after the name", () => {
  assertEquals(tidyIngredient("q.b. di sale"), "sale q.b.");
  assertEquals(tidyIngredient("q.b. sale"), "sale q.b.");
  assertEquals(tidyIngredient("Q.B. d'olio a crudo"), "olio a crudo q.b.");
  for (const same of ["sale q.b.", "200 g di farina", "basilico", "q.b.", ""]) {
    assertEquals(tidyIngredient(same), same);
  }
});
