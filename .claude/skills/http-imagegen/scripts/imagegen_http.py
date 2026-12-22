#!/usr/bin/env python3
"""Direct Gemini and OpenAI-compatible image generation and editing with stdlib only."""

import argparse
import base64
import json
import math
import mimetypes
import re
import os
import pathlib
import ssl
import sys
import time
import urllib.error
import urllib.request
import uuid

SSL_CONTEXT = ssl.create_default_context()
SSL_CONTEXT.options |= getattr(ssl, "OP_IGNORE_UNEXPECTED_EOF", 0)

RETRIES = 2
RETRY_DELAY = 2


def endpoint(base_url: str, route: str) -> str:
    base = base_url.rstrip("/")
    if not base.endswith("/v1"):
        base += "/v1"
    return base + route


def write_result(payload: dict, out: pathlib.Path) -> str:
    items = payload.get("data") or []
    if not items:
        raise RuntimeError("Response did not contain data[0].")
    item = items[0]
    value = item.get("b64_json")
    if value:
        raw = base64.b64decode(value)
        source = "b64_json"
    else:
        url = item.get("url")
        if not url:
            raise RuntimeError("Response contained neither b64_json nor url.")
        download = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0", "Accept": "image/*"})
        with urllib.request.urlopen(download, timeout=300, context=SSL_CONTEXT) as response:
            raw = response.read()
        source = "url"
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_bytes(raw)
    return source


def request(url: str, headers: dict, body: bytes) -> dict:
    headers = {"User-Agent": "Mozilla/5.0", "Accept": "application/json", **headers}
    for attempt in range(RETRIES + 1):
        req = urllib.request.Request(url, data=body, headers=headers, method="POST")
        try:
            with urllib.request.urlopen(req, timeout=300, context=SSL_CONTEXT) as response:
                return json.loads(response.read().decode("utf-8"))
        except urllib.error.HTTPError as exc:
            detail = exc.read().decode("utf-8", errors="replace")
            if (exc.code >= 500 or exc.code == 429) and attempt < RETRIES:
                print(f"HTTP {exc.code}, retrying ({attempt + 1}/{RETRIES})...", file=sys.stderr)
                time.sleep(RETRY_DELAY)
                continue
            raise RuntimeError(f"HTTP {exc.code}: {detail}") from exc
        except (urllib.error.URLError, OSError) as exc:
            if attempt < RETRIES:
                print(f"Network error ({getattr(exc, 'reason', exc)}), retrying ({attempt + 1}/{RETRIES})...", file=sys.stderr)
                time.sleep(RETRY_DELAY)
                continue
            raise RuntimeError(f"Network error: {getattr(exc, 'reason', exc)}") from exc
    raise RuntimeError("Request failed after retries.")


def credentials() -> tuple[str, str]:
    key = os.environ.get("IMAGEGEN_OPENAI_API_KEY")
    base = os.environ.get("IMAGEGEN_OPENAI_BASE_URL")
    if not key or not base:
        raise RuntimeError("Set IMAGEGEN_OPENAI_API_KEY and IMAGEGEN_OPENAI_BASE_URL.")
    return key, base


def gemini(args: argparse.Namespace) -> None:
    key, base = credentials()
    model = args.model.removeprefix("models/")
    if not re.fullmatch(r"[A-Za-z0-9._-]+", model):
        raise ValueError("Invalid Gemini model name.")
    base = base.rstrip("/").removesuffix("/v1").removesuffix("/v1beta")
    url = f"{base}/v1beta/models/{model}:generateContent"
    if getattr(args, "n", 1) != 1:
        raise ValueError("Gemini supports one output per invocation.")
    parts = [{"text": args.prompt}]
    for path in getattr(args, "image", []):
        mime = mimetypes.guess_type(str(path))[0]
        if mime not in {"image/png", "image/jpeg", "image/webp", "image/heic", "image/heif"}:
            raise ValueError(f"Unsupported Gemini image type: {path}")
        raw = path.read_bytes()
        data = f"<{len(raw)} bytes>" if args.dry_run else base64.b64encode(raw).decode()
        parts.append({"inlineData": {"mimeType": mime, "data": data}})
    config = {"responseModalities": ["TEXT", "IMAGE"]}
    if args.size:
        match = re.fullmatch(r"([1-9][0-9]*)[x:]([1-9][0-9]*)", args.size)
        if not match:
            raise ValueError("Use --size WIDTHxHEIGHT or W:H for Gemini.")
        w, h = map(int, match.groups())
        d = math.gcd(w, h)
        config["imageConfig"] = {"aspectRatio": f"{w // d}:{h // d}"}
    payload = {"contents": [{"role": "user", "parts": parts}], "generationConfig": config}
    if args.dry_run:
        print(json.dumps({"url": url, "payload": payload, "out": str(args.out)}, indent=2))
        return
    result = request(url, {"x-goog-api-key": key, "Content-Type": "application/json"},
                     json.dumps(payload).encode())
    reasons = []
    for candidate in result.get("candidates", []):
        reasons.append(candidate.get("finishReason", "unknown"))
        for part in candidate.get("content", {}).get("parts", []):
            item = part.get("inlineData") or part.get("inline_data") or {}
            mime = item.get("mimeType") or item.get("mime_type", "")
            if not part.get("thought") and mime.startswith("image/") and item.get("data"):
                raw = base64.b64decode(item["data"], validate=True)
                args.out.parent.mkdir(parents=True, exist_ok=True)
                args.out.write_bytes(raw)
                print(f"IMAGE_SAVED={mime}:{args.out}")
                return
    reason = result.get("promptFeedback", {}).get("blockReason") or ", ".join(reasons)
    raise RuntimeError(f"Gemini returned no image ({reason or 'unknown reason'}).")


def generate(args: argparse.Namespace) -> None:
    key, base = credentials()
    url = endpoint(base, "/images/generations")
    payload = {
        "model": args.model,
        "prompt": args.prompt,
        "size": args.size,
        "quality": args.quality,
        "n": args.n,
        "output_format": args.output_format,
    }
    if args.dry_run:
        print(json.dumps({"url": url, "payload": payload, "out": str(args.out)}, indent=2))
        return
    result = request(url, {"Authorization": f"Bearer {key}", "Content-Type": "application/json"}, json.dumps(payload).encode())
    print(f"IMAGE_SAVED={write_result(result, args.out)}:{args.out}")


def multipart(fields: dict[str, str], images: list[pathlib.Path]) -> tuple[bytes, str]:
    boundary = "----http-imagegen-" + uuid.uuid4().hex
    chunks: list[bytes] = []
    for name, value in fields.items():
        chunks += [f"--{boundary}\r\n".encode(), f'Content-Disposition: form-data; name="{name}"\r\n\r\n'.encode(), value.encode(), b"\r\n"]
    for image in images:
        chunks += [f"--{boundary}\r\n".encode(), f'Content-Disposition: form-data; name="image"; filename="{image.name}"\r\nContent-Type: image/png\r\n\r\n'.encode(), image.read_bytes(), b"\r\n"]
    chunks += [f"--{boundary}--\r\n".encode()]
    return b"".join(chunks), boundary


def edit(args: argparse.Namespace) -> None:
    key, base = credentials()
    fields = {"model": args.model, "prompt": args.prompt, "size": args.size}
    body, boundary = multipart(fields, args.image)
    if args.dry_run:
        print(json.dumps({"url": endpoint(base, "/images/edits"), "fields": fields, "images": [str(image) for image in args.image], "out": str(args.out)}, indent=2))
        return
    result = request(endpoint(base, "/images/edits"), {"Authorization": f"Bearer {key}", "Content-Type": f"multipart/form-data; boundary={boundary}"}, body)
    print(f"IMAGE_SAVED={write_result(result, args.out)}:{args.out}")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="command", required=True)
    gen = sub.add_parser("generate")
    gen.add_argument("--prompt", required=True)
    gen.add_argument("--model", default="gpt-image-2")
    gen.add_argument("--size")
    gen.add_argument("--quality", default="medium")
    gen.add_argument("--n", type=int, default=1)
    gen.add_argument("--output-format", default="png")
    gen.add_argument("--out", type=pathlib.Path, required=True)
    gen.add_argument("--dry-run", action="store_true")
    gen.set_defaults(func=generate)
    edit_parser = sub.add_parser("edit")
    edit_parser.add_argument("--image", type=pathlib.Path, action="append", required=True)
    edit_parser.add_argument("--prompt", required=True)
    edit_parser.add_argument("--model", default="gpt-image-2")
    edit_parser.add_argument("--size")
    edit_parser.add_argument("--out", type=pathlib.Path, required=True)
    edit_parser.add_argument("--dry-run", action="store_true")
    edit_parser.set_defaults(func=edit)
    args = parser.parse_args()
    try:
        if args.model.removeprefix("models/").startswith(("gemini-", "nano-banana-")):
            gemini(args)
        else:
            args.size = args.size or "1024x1024"
            args.func(args)
    except (RuntimeError, OSError, ValueError) as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
