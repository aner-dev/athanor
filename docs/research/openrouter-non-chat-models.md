# Non-chat models on OpenRouter — why they do not belong in `/models`

**Date:** 2026-11-14
**Status:** Settled by documentation; no config change recommended
**Scope:** Image generation, text-to-speech, audio and video models on OpenRouter, and whether
they should be exposed in gentle-shell's `/model` picker.

## Verdict

**They cannot appear in `/model` by design, and adding them to `models.json` would not make them
appear.** This is not a preference or a policy call — it is a schema constraint in pi, verified
against the installed version's own documentation.

Image and audio models are a **separate model class** with their own discriminant
(`type: "image"`, `type: "classifier"`) and their own API implementation. They are reached
through the `codemode` tool, not through the chat picker.

## The constraint

`models.json` entries declare **input** modalities only:

```
| `input` | `("text" | "image")[]` | `["text"]` |
```

There is no output-modality field on a chat model entry. From
`pi-coding-agent/docs/models-configuration.md`, installed at `4.8.0-1.5.2` / pi `1.5.2`.

And from `docs/custom-provider.md` on registering a provider's model list:

> Supplying `models` in the legacy form replaces that provider's models across chat, image, and
> classifier operations. An omitted `type` means `"chat"`; **image and classifier models require
> explicit discriminants and implementations keyed by their `api` values** through the `images`
> and `classifiers` fields.

The decisive line, from `docs/models.md`:

> Like classifier models, **image models do not appear in `/model`**; the model reaches them
> through the `codemode` tool.

## Why an orchestrator cannot be an image model

This is the structural reason, independent of the schema. An orchestrator requires:

- `tools` — a tool-call contract
- `tool_choice` — the ability to be forced into a tool call
- a multi-turn loop that consumes tool results and continues

A text-to-image endpoint has none of these. It takes a prompt and returns image blocks. There is
no conversation, no tool loop, no `finish_reason: tool_calls`. Putting one in the orchestrator
seat would not degrade gracefully — it would be a category error.

## What OpenRouter actually serves

Measured 2026-11-14: **471 models total, 452 text-only.** The non-text surface:

| Output modalities | Count |
| --- | --- |
| `text` only | 452 |
| `image` + `text` | 10 |
| `text` + `audio` | 4 |
| `text` + `image` (routers) | 3 |
| `text` + `video` | 2 |

The ones relevant to content creation:

| Model | Output | Price (in / out per M) |
| --- | --- | --- |
| `google/gemini-3-pro-image` | image | $2.00 / $12.00 |
| `google/gemini-3.1-flash-image` | image | $0.50 / $3.00 |
| `google/gemini-2.5-flash-image` | image | $0.30 / $2.50 |
| `google/gemini-nano-banana-2.1` | image | $1.50 / $7.50 |
| `openai/gpt-5-image` | image | $10.00 / $10.00 |
| `openai/gpt-5-image-mini` | image | $2.50 / $2.00 |
| `openai/gpt-5.4-image-2` | image | $8.00 / $15.00 |
| `openai/gpt-audio` | audio | $2.50 / $10.00 |
| `openai/gpt-audio-mini` | audio | $0.60 / $2.40 |
| `google/lyria-3-pro-preview` | **audio** | **$0 / $0** |
| `google/lyria-3-clip-preview` | **audio** | **$0 / $0** |
| `google/gemini-omni-1.2-flash` | video | $1.50 / $9.00 |
| `openrouter/auto` | router | variable |

The two Lyria models are free but are **audio-output**, not chat — they remain codemode-only.

## How they are actually reached

From `docs/models.md`, the supported path:

```js
const painter = await models.getModelOfType("image", "openrouter", "google/gemini-2.5-flash-image");
const result = await models.generateImages(painter, {
  input: [{ type: "text", text: "A red fox in the snow, watercolor" }],
});
if (result.stopReason !== "stop") return result.errorMessage;
for (const block of result.output) if (block.type === "image") image(block);
```

Properties of this path that make it the right home:

- Same credential as chat models (`OPENROUTER_API_KEY`), no extra auth setup.
- Usage is attributed to the `codemode` tool result, so it lands in session cost and `/session`.
- Generated images are **not** written to disk — they exist only in the result blocks.
- Scripts list candidates with `models.getAvailableOfType("image")`.
- Image generation can take minutes; `codemode`'s `timeout_ms` must not be set short for it.

Extensions can call `ctx.modelRegistry.generateImages()` directly, without codemode.

## Recommendation

**Do not add image, audio or video models to `models.json` or `enabledModels`.** They would not
render in the picker, and a chat entry for one would be a schema lie that silently fails at
request time.

If image or music generation is wanted, it is a **separate codemode feature**: a script that calls
`models.generateImages()`, with the target model named in the script rather than in the picker.
That keeps the picker honest and puts spend where it can be attributed.

The existing picker scope is correct as-is: chat models with text input, which is what an
orchestrator, a worker, a reviewer and a judge all are.

## Sources

- `pi-coding-agent@1.5.2` docs (installed at `~/.gentle-shell/versions/4.8.0-1.5.2/`):
  `models-configuration.md`, `models.md`, `custom-provider.md`, `codemode.md`, `cli.md`
- Local: `GET https://openrouter.ai/api/v1/models`, 2026-11-14, 471 models enumerated