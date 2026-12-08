// Which AI provider the recipe functions use, from the function secrets.

/** Where recipe content goes: an OpenAI-compatible API and its models. */
export interface Provider {
  name: "deepinfra" | "groq";
  baseUrl: string;
  key: string;
  whisperModel: string;
  chatModel: string;
  /** Reads screenshots (link-recipe). */
  visionModel: string;
}

/**
 * DeepInfra if DEEPINFRA_API_KEY is set, else Groq if GROQ_API_KEY is set,
 * else null. Both speak the same OpenAI-compatible API.
 */
export function pickProvider(env: (name: string) => string | undefined): Provider | null {
  const deepinfra = env("DEEPINFRA_API_KEY")?.trim();
  if (deepinfra) {
    return {
      name: "deepinfra",
      baseUrl: "https://api.deepinfra.com/v1/openai",
      key: deepinfra,
      // Models that handle it/en/es/fr (DeepInfra prices, Dec 2026):
      // Whisper turbo $0.0002/min; Mistral Small 3.2 $0.075 in / $0.20 out per
      // 1M tokens (a recording is a few thousand tokens: well under a cent).
      whisperModel: "openai/whisper-large-v3-turbo",
      chatModel: "mistralai/Mistral-Small-3.2-24B-Instruct-2506",
      // Cheapest DeepInfra model that reads images and Italian (Dec 2026).
      visionModel: "meta-llama/Llama-4-Scout-17B-16E-Instruct",
    };
  }
  const groq = env("GROQ_API_KEY")?.trim();
  if (groq) {
    return {
      name: "groq",
      baseUrl: "https://api.groq.com/openai/v1",
      key: groq,
      whisperModel: "whisper-large-v3-turbo",
      chatModel: "openai/gpt-oss-120b",
      visionModel: "meta-llama/llama-4-scout-17b-16e-instruct",
    };
  }
  return null;
}

