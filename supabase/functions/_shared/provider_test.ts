import { assertEquals } from "jsr:@std/assert@1";
import { pickProvider } from "./provider.ts";

Deno.test("pickProvider prefers DeepInfra, then Groq, else null", () => {
  const env = (vars: Record<string, string>) => (name: string) => vars[name];

  const both = pickProvider(env({ DEEPINFRA_API_KEY: "di", GROQ_API_KEY: "gq" }));
  assertEquals(both, {
    name: "deepinfra",
    baseUrl: "https://api.deepinfra.com/v1/openai",
    key: "di",
    whisperModel: "openai/whisper-large-v3-turbo",
    chatModel: "mistralai/Mistral-Small-3.2-24B-Instruct-2506",
    visionModel: "meta-llama/Llama-4-Scout-17B-16E-Instruct",
  });

  const groq = pickProvider(env({ GROQ_API_KEY: "gq" }));
  assertEquals(groq, {
    name: "groq",
    baseUrl: "https://api.groq.com/openai/v1",
    key: "gq",
    whisperModel: "whisper-large-v3-turbo",
    chatModel: "openai/gpt-oss-120b",
    visionModel: "meta-llama/llama-4-scout-17b-16e-instruct",
  });

  assertEquals(pickProvider(env({ DEEPINFRA_API_KEY: "  ", GROQ_API_KEY: "gq" }))?.name, "groq");
  assertEquals(pickProvider(env({})), null);
  assertEquals(pickProvider(env({ DEEPINFRA_API_KEY: "", GROQ_API_KEY: "" })), null);
});
