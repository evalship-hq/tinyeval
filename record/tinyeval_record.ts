// Records an AI call your app made, as one line of JSON.
//
// In an eval run, tinyeval sets TINYEVAL_CALLS to a file and the call goes there, so a failing eval shows every call
// it made. Elsewhere, with TINYEVAL_CALLS_URL set, the call is posted there in the background, with
// TINYEVAL_CALLS_KEY as a bearer token. With neither set, it does nothing.
//
// Copy this file into your app: it needs no package, and runs on Node 20.16 and up, Bun, Deno and edge runtimes.
// The fields: https://github.com/evalship-hq/tinyeval/blob/main/formats.md

export interface Call {
  call: string;
  input?: string;
  output?: string;
  context?: string;
  error?: string;
  kind?: "tool" | "step";
  model?: string;
  session?: string;
  user?: string;
  release?: string;
  duration_ms?: number;
  input_tokens?: number;
  output_tokens?: number;
  cost?: number;
  trace_id?: string;
  span_id?: string;
  parent_span_id?: string;
  properties?: Record<string, unknown>;
}

// No import of node:fs or process, so edge runtimes that have neither can load this file.
const node = (globalThis as { process?: any }).process;
const env = (name: string): string | undefined => node?.env?.[name] || undefined;

// Returns the promise that posts the call, to hand to waitUntil where the response may end the function first.
export function record(call: Call, options: { url?: string; key?: string } = {}): Promise<void> | undefined {
  const path = env("TINYEVAL_CALLS");
  if (path) {
    // An eval run: its calls stay out of production's. Written at once, as tinyeval reads it right after the reply.
    node?.getBuiltinModule?.("node:fs")?.appendFileSync(path, JSON.stringify(call) + "\n");
    return undefined;
  }
  const url = options.url ?? env("TINYEVAL_CALLS_URL");
  if (!url) return undefined;
  return post(url, options.key ?? env("TINYEVAL_CALLS_KEY"), call).then(
    () => undefined,
    (e) => console.error(`tinyeval: couldn't send the call ${call.call}: ${e}`), // never in the app's way
  );
}

// Posts body as JSON and returns the reply. Throws on a network error or an error status, with its body.
export async function post(url: string, key: string | undefined, body: unknown, timeoutMs = 5000): Promise<string> {
  const headers: Record<string, string> = { "Content-Type": "application/json", "User-Agent": "tinyeval-record/1" };
  if (key) headers.Authorization = `Bearer ${key}`;
  const response = await fetch(url, { method: "POST", headers, body: JSON.stringify(body), signal: AbortSignal.timeout(timeoutMs) });
  const text = await response.text();
  if (!response.ok) throw new Error(`${response.status}: ${text.slice(0, 500)}`);
  return text;
}
