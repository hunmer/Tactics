---
name: http-imagegen
description: Generate and edit raster images through Gemini native or OpenAI-compatible HTTP endpoints using IMAGEGEN_OPENAI_API_KEY and IMAGEGEN_OPENAI_BASE_URL. Use when image generation must bypass the built-in image tool or SDK, especially with custom proxies such as api.hyhawang.com, gpt-image-2, synchronous generations, or image edits.
---

# HTTP Imagegen

Use the bundled `scripts/imagegen_http.py` for every request. It uses Python's
standard library and sends requests directly to `/v1/images/generations` or
`/v1/images/edits`, or Gemini native `/v1beta/models/{model}:generateContent`.

## Credentials

Read `IMAGEGEN_OPENAI_API_KEY` and `IMAGEGEN_OPENAI_BASE_URL` from the
environment. Never print or request the key value. The script normalizes the API version for the selected protocol.

## Gemini native generation and editing

Models starting with `gemini-` or `nano-banana-` use Gemini native requests
with x-goog-api-key. An optional models/ prefix is accepted. No fallback.

```bash
python3 scripts/imagegen_http.py generate --model gemini-nano-banana-3 --prompt "A ceramic mug" --size 16:9 --out outputs/mug.png
python3 scripts/imagegen_http.py edit --model gemini-nano-banana-3 --image outputs/mug.png --prompt "Make the mug blue" --out outputs/blue.png
```

Repeat --image for ordered references. Omit --size for model defaults.
WIDTHxHEIGHT is reduced to an aspect ratio only. Use a model-supported ratio.
Quality and output-format are OpenAI-only. Gemini saves the first final image
in its original encoding and prints its MIME type. Dry runs omit image bytes.

## Generate

```powershell
python scripts/imagegen_http.py generate `
  --prompt "A clean product photo of a ceramic mug, no text" `
  --size 1024x1024 `
  --out outputs/mug.png
```

The script accepts JSON responses containing `data[0].b64_json`, a data URI,
or `data[0].url`, and writes decoded image bytes to the requested path.

## Edit

```powershell
python scripts/imagegen_http.py edit `
  --image input.png `
  --prompt "Replace only the background with a studio wall" `
  --out outputs/edited.png
```

Edits use multipart form data and preserve the input image as an explicit
reference. State invariants in the prompt (for example, "change only the
background; keep the subject unchanged").

### Multiple reference images

Pass `--image` more than once to upload multiple references in one edit
request. Images keep their command-line order and can be addressed in the
prompt as `#1`, `#2`, and so on. Give every reference one explicit role so the
model does not blend unrelated layout, subject, and style cues.

```powershell
python scripts/imagegen_http.py edit `
  --image structure-reference.png `
  --image style-reference.png `
  --prompt "#1 controls composition and proportions. #2 controls palette and rendering style." `
  --out outputs/edited.png
```

For style transfer, state what must come from each numbered reference and what
must not be copied. Do not combine references into a contact sheet when the
endpoint supports multiple images; direct numbered references preserve the
relationship more reliably.

## Diagnostics

Use `--dry-run` to inspect the normalized endpoint, model, payload, and output
path without making a network request. For a server rejection, the script
prints the HTTP status and response body without exposing authorization data.
Do not silently switch models or endpoints after a permission error; report the
service response and verify account/model access.

## Constraints

- Default model is `gpt-image-2`; pass `--model` only when the provider documents another supported model.
- Use synchronous endpoints by default. Async image tasks require provider-side object storage and polling, which this skill does not implement.
- Keep generated assets in the user-requested location; otherwise use `outputs/`.
- Keep prompts original and avoid requesting exact copyrighted characters, logos, or game UI.
