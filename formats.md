# tinyeval's formats

tinyeval reads and writes two kinds of file, each one JSON object a line: the AI calls an app records, and the results of an eval run. Any tool can write or read them.

## AI calls

One object a line, unindented. [record/](record/) writes them in Python, Ruby and TypeScript.

| Field | Type | Holds |
|---|---|---|
| `call` | string, required | the call's name, the same each time, such as `support-chat` |
| `input` | string | what the user sent, or the data the call got: not the whole prompt |
| `context` | string | the rest of what the model got: its instructions first, then retrieved chunks, documents and tool results |
| `output` | string | the answer as the app got it, `""` when the call failed |
| `error` | string | why the call failed |
| `kind` | `"tool"` or `"step"` | a tool call or an agent's step, not a model call |
| `model` | string | the model's id |
| `session` | string | the chat or job the call belongs to |
| `user` | string | a hash of the app's own user id, never an email or a name |
| `release` | string | the commit the running app was built from |
| `duration_ms` | number | how long the call took |
| `input_tokens`, `output_tokens` | number | `input_tokens` counts cached tokens too |
| `cost` | number | in dollars |
| `trace_id`, `span_id`, `parent_span_id` | string | an agent's calls as a tree |
| `properties` | object | anything else worth seeing next to the call |

Where the lines go:

1. **In an eval run,** tinyeval sets `TINYEVAL_CALLS` to a file for each test case. The app appends its calls to it, and tinyeval keeps them with the eval.
2. **To a file in production,** with `TINYEVAL_CALLS` set there too. `tinyeval -c FILE` grades them with the eval files' `each_call` lines.
3. **To an HTTP endpoint,** set as `TINYEVAL_CALLS_URL`: a `POST` with the object as its body, `Content-Type: application/json`, and `Authorization: Bearer KEY` when `TINYEVAL_CALLS_KEY` is set. A 2xx status means it was kept. An endpoint may also take several at once as `{"calls": [...]}`.

A recorder never gets in the app's way: it posts in the background with a 5-second timeout, and logs a failure without raising it. It sends nothing in an eval run, so test traffic stays out of production's numbers.

### In OpenTelemetry

An app that already sends OpenTelemetry traces has these fields in them. OpenTelemetry's [GenAI semantic conventions](https://github.com/open-telemetry/semantic-conventions-genai) are still in development:

| Field | OpenTelemetry |
|---|---|
| `call` | `gen_ai.prompt.name`, or `gen_ai.tool.name` for a tool |
| `input` | the last user message in `gen_ai.input.messages` |
| `context` | `gen_ai.system_instructions` |
| `output` | `gen_ai.output.messages` |
| `error` | `error.type`, with the span's error status |
| `kind` | `"tool"` when `gen_ai.operation.name` is `execute_tool` |
| `model` | `gen_ai.response.model`, else `gen_ai.request.model` |
| `session` | `gen_ai.conversation.id` |
| `user` | `user.id` |
| `release` | the resource's `service.version` |
| `duration_ms` | the span's duration |
| `input_tokens`, `output_tokens` | `gen_ai.usage.input_tokens`, `gen_ai.usage.output_tokens` |
| `cost` | none yet |
| `trace_id`, `span_id`, `parent_span_id` | the span's own |
| `properties` | the span's other attributes |

## Eval results

`eval-results.json` is `{"evals": [...]}` with one object a line, one per run of an eval:

| Field | Holds |
|---|---|
| `suite` | the eval file's name |
| `key` | the test case's name, or `TEST CASE / CHECK` for a `check` |
| `passed` | `true` or `false` |
| `file` | the eval file's path |
| `targets` | the code the test case covers, as `FILE#NAME` |
| `duration_ms` | how long the run took |
| `input`, `output` | what the AI call got and answered |
| `failure` | why it failed |
| `cost_usd` | what the run's AI calls cost |
| `calls` | the AI calls the run recorded, as above |
| `metadata.couldnt_run` | why the run couldn't run: its AI call or the judge broke, so it says nothing about the reply |
| `metadata.every_run` | `true` when every run must pass |
| `otel` | the id tinyeval added to the run's OpenTelemetry resource as `evalship.eval` |

With `-n 3`, an eval has 3 objects with the same `suite` and `key`. It passes when at least half of the runs that could run pass, or every one of them with `every_run`.
