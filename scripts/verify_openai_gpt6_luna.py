#!/usr/bin/env python3
"""Verify OpenAI Chat Completions requests target gpt-6-luna.

Mirrors EmberWatch/Services/OpenAIChatCompletions.swift so the GPT-4.x
retirement migration can be checked without an iOS simulator. Run from
the repo root:

    python3 scripts/verify_openai_gpt6_luna.py
"""

from __future__ import annotations

import base64
import json
import pathlib
import re
import sys
from typing import Any

ROOT = pathlib.Path(__file__).resolve().parents[1]
SWIFT_ROOT = ROOT / "EmberWatch"
PBXPROJ = ROOT / "EmberWatch.xcodeproj" / "project.pbxproj"

RETIRED_MODEL_IDS = (
    "gpt-4o",
    "gpt-4o-mini",
    "gpt-4.1",
    "gpt-4.1-mini",
    "gpt-4.1-nano",
)
MODEL = "gpt-6-luna"
REASONING_EFFORT = "none"
ENDPOINT = "https://api.openai.com/v1/chat/completions"
SKIP_SOURCE_SUFFIXES = (".png", ".jpg", ".jpeg", ".webp", ".atlas")

MEAL_ITEM_FIELDS = (
    "name",
    "estimated_portion",
    "grams",
    "calories",
    "protein_g",
    "carbs_g",
    "fat_g",
    "sodium_mg",
    "confidence",
)
MEAL_TOTAL_FIELDS = ("calories", "protein_g", "carbs_g", "fat_g", "sodium_mg")
LABEL_FIELDS = (
    "name",
    "serving_size_text",
    "serving_grams",
    "servings_per_container",
    "calories",
    "protein_g",
    "carbs_g",
    "sugars_g",
    "fiber_g",
    "fat_g",
    "saturated_fat_g",
    "sodium_mg",
)


def read(path: pathlib.Path) -> str:
    return path.read_text(encoding="utf-8")


def iter_source_files() -> list[pathlib.Path]:
    files: list[pathlib.Path] = []
    for path in ROOT.rglob("*"):
        if not path.is_file():
            continue
        if any(part in {".git", "Spine", "Assets.xcassets", "docs"} for part in path.parts):
            continue
        if path.suffix.lower() in SKIP_SOURCE_SUFFIXES:
            continue
        files.append(path)
    return files


def request_body(
    messages: list[Any],
    temperature: float | None = None,
    max_completion_tokens: int | None = None,
    response_format: dict[str, Any] | None = None,
) -> dict[str, Any]:
    """Python port of OpenAIChatCompletions.requestBody."""
    body: dict[str, Any] = {
        "model": MODEL,
        "reasoning_effort": REASONING_EFFORT,
        "messages": messages,
    }
    if temperature is not None:
        body["temperature"] = temperature
    if max_completion_tokens is not None:
        body["max_completion_tokens"] = max_completion_tokens
    if response_format is not None:
        body["response_format"] = response_format
    return body


def json_schema_format(name: str, schema: Any) -> dict[str, Any]:
    return {
        "type": "json_schema",
        "json_schema": {
            "name": name,
            "strict": True,
            "schema": schema,
        },
    }


def jpeg_data_uri(jpeg_data: bytes) -> str:
    return "data:image/jpeg;base64," + base64.b64encode(jpeg_data).decode("ascii")


def vision_user_content(text: str, jpeg_data: bytes, detail: str = "high") -> list[dict[str, Any]]:
    return [
        {"type": "text", "text": text},
        {
            "type": "image_url",
            "image_url": {
                "url": jpeg_data_uri(jpeg_data),
                "detail": detail,
            },
        },
    ]


def extract_json_object(content: str) -> str:
    """Python port of FoodScanService.extractJSONObject."""
    trimmed = content.strip()
    if trimmed.startswith("```"):
        inner = trimmed
        newline = inner.find("\n")
        if newline != -1:
            inner = inner[newline + 1 :]
        if inner.endswith("```"):
            inner = inner[:-3]
        return inner.strip()
    start = trimmed.find("{")
    end = trimmed.rfind("}")
    if start != -1 and end != -1:
        return trimmed[start : end + 1]
    return trimmed


def parse_scan_payload(content: str) -> dict[str, Any]:
    payload = json.loads(extract_json_object(content))
    if "items" not in payload or "totals" not in payload:
        raise ValueError("scan payload missing items or totals")
    return payload


def parse_label_payload(content: str) -> dict[str, Any]:
    payload = json.loads(extract_json_object(content))
    if not isinstance(payload, dict):
        raise ValueError("label payload is not an object")
    return payload


def parse_chat_content(envelope: dict[str, Any]) -> str:
    choices = envelope.get("choices") or []
    if not choices:
        raise ValueError("no choices")
    content = choices[0].get("message", {}).get("content")
    if not isinstance(content, str) or not content.strip():
        raise ValueError("missing message content")
    return content


def assert_luna_compatible(body: dict[str, Any], *, expect_vision: bool, expect_schema: bool) -> None:
    if body.get("model") != MODEL:
        raise AssertionError(f"expected model {MODEL!r}, got {body.get('model')!r}")
    if body.get("reasoning_effort") != REASONING_EFFORT:
        raise AssertionError("gpt-6-luna must send reasoning_effort=none (default is medium)")
    if "max_tokens" in body:
        raise AssertionError("gpt-6-luna rejects max_tokens; use max_completion_tokens")
    if "temperature" in body and body.get("reasoning_effort") != "none":
        raise AssertionError("temperature is only valid when reasoning_effort is none")
    temperature = body.get("temperature")
    if temperature is not None and not (0 <= float(temperature) <= 2):
        raise AssertionError(f"temperature {temperature} is outside 0...2")
    messages = body.get("messages")
    if not isinstance(messages, list) or not messages:
        raise AssertionError("messages must be a non-empty array")
    if expect_schema:
        response_format = body.get("response_format")
        if not isinstance(response_format, dict):
            raise AssertionError("response_format missing")
        if response_format.get("type") != "json_schema":
            raise AssertionError("response_format.type must be json_schema")
        schema_wrapper = response_format.get("json_schema")
        if not isinstance(schema_wrapper, dict):
            raise AssertionError("json_schema wrapper missing")
        name = schema_wrapper.get("name")
        if not isinstance(name, str) or not re.fullmatch(r"[A-Za-z0-9_-]{1,64}", name):
            raise AssertionError(f"invalid json_schema.name: {name!r}")
        if schema_wrapper.get("strict") is not True:
            raise AssertionError("json_schema.strict must be true")
        schema = schema_wrapper.get("schema")
        if not isinstance(schema, dict) or schema.get("type") != "object":
            raise AssertionError("json_schema.schema must be an object schema")
        if schema.get("additionalProperties") is not False:
            raise AssertionError("strict json_schema objects need additionalProperties: false")
    if expect_vision:
        found_image = False
        for message in messages:
            content = message.get("content")
            if not isinstance(content, list):
                continue
            for part in content:
                if part.get("type") != "image_url":
                    continue
                image = part.get("image_url") or {}
                url = image.get("url")
                if not isinstance(url, str) or not url.startswith("data:image/jpeg;base64,"):
                    raise AssertionError("vision part must be a JPEG data URI")
                if image.get("detail") not in {None, "auto", "low", "high", "original"}:
                    raise AssertionError(f"unsupported image_url.detail: {image.get('detail')!r}")
                found_image = True
        if not found_image:
            raise AssertionError("expected an image_url content part")
    json.dumps(body)


def meal_schema_from_swift() -> dict[str, Any]:
    text = read(SWIFT_ROOT / "Services" / "FoodScanService.swift")
    match = re.search(
        r"func jsonSchemaObject\(\)[\s\S]+?let json = \"\"\"\n([\s\S]+?)\n\s+\"\"\"",
        text,
    )
    if not match:
        raise AssertionError("could not extract meal json schema from FoodScanService.swift")
    return json.loads(match.group(1))


def label_schema_from_swift() -> dict[str, Any]:
    text = read(SWIFT_ROOT / "Services" / "FoodScanService.swift")
    match = re.search(
        r"let schemaJSON = \"\"\"\n([\s\S]+?)\n\s+\"\"\"",
        text,
    )
    if not match:
        raise AssertionError("could not extract label json schema from FoodScanService.swift")
    return json.loads(match.group(1))


def meal_scan_body(jpeg_data: bytes) -> dict[str, Any]:
    return request_body(
        messages=[
            {"role": "system", "content": "estimate nutrition from a photo"},
            {
                "role": "user",
                "content": vision_user_content("Identify every food item in this photo.", jpeg_data),
            },
        ],
        temperature=0.2,
        response_format=json_schema_format("food_scan_result", meal_schema_from_swift()),
    )


def label_scan_body(jpeg_data: bytes) -> dict[str, Any]:
    return request_body(
        messages=[
            {"role": "system", "content": "transcribe Nutrition Facts"},
            {
                "role": "user",
                "content": vision_user_content(
                    "Read this nutrition or supplement facts label.", jpeg_data
                ),
            },
        ],
        temperature=0,
        response_format=json_schema_format("nutrition_label", label_schema_from_swift()),
    )


def check_in_body() -> dict[str, Any]:
    return request_body(
        messages=[{"role": "system", "content": "You are Ember."}, {"role": "user", "content": "Hi"}],
        temperature=0.7,
        max_completion_tokens=220,
    )


def test_repo_has_no_retired_gpt4_model_ids() -> None:
    # Match string literals that would actually be sent as a model ID.
    pattern = re.compile(
        r"""['"](?:gpt-4o-mini|gpt-4o|gpt-4\.1-mini|gpt-4\.1-nano|gpt-4\.1)['"]"""
    )
    hits: list[str] = []
    for path in iter_source_files():
        try:
            text = read(path)
        except UnicodeDecodeError:
            continue
        if path.resolve() == pathlib.Path(__file__).resolve():
            continue
        if pattern.search(text):
            hits.append(str(path.relative_to(ROOT)))
    if hits:
        raise AssertionError("retired GPT-4.x model IDs still present in: " + ", ".join(hits))


def test_swift_helper_pins_luna_and_none() -> None:
    text = read(SWIFT_ROOT / "Services" / "OpenAIChatCompletions.swift")
    if 'modelName = "gpt-6-luna"' not in text:
        raise AssertionError("OpenAIChatCompletions must pin gpt-6-luna")
    if 'reasoningEffort = "none"' not in text:
        raise AssertionError("OpenAIChatCompletions must pin reasoning effort none")
    if ENDPOINT not in text:
        raise AssertionError("OpenAIChatCompletions must keep the chat completions endpoint")
    if '"max_completion_tokens"' not in text:
        raise AssertionError("OpenAIChatCompletions must send max_completion_tokens, not max_tokens")
    if '"max_tokens"' in text:
        raise AssertionError("OpenAIChatCompletions must not send max_tokens")


def test_call_sites_use_shared_helper() -> None:
    food = read(SWIFT_ROOT / "Services" / "FoodScanService.swift")
    check_in = read(SWIFT_ROOT / "Views" / "CheckInView.swift")
    pbx = read(PBXPROJ)
    for needle in (
        "OpenAIChatCompletions.requestBody(",
        "OpenAIChatCompletions.visionUserContent(",
        "OpenAIChatCompletions.jsonSchemaFormat(",
        "OpenAIChatCompletions.endpoint",
        'name: "food_scan_result"',
        'name: "nutrition_label"',
        "temperature: 0.2",
        "temperature: 0",
    ):
        if needle not in food:
            raise AssertionError(f"FoodScanService.swift missing {needle}")
    for needle in (
        "OpenAIChatCompletions.requestBody(",
        "OpenAIChatCompletions.endpoint",
        "maxCompletionTokens: 220",
        "temperature: 0.7",
    ):
        if needle not in check_in:
            raise AssertionError(f"CheckInView.swift missing {needle}")
    if "OpenAIChatCompletions.swift in Sources" not in pbx:
        raise AssertionError("pbxproj must compile OpenAIChatCompletions.swift")


def test_meal_scan_payload_is_luna_compatible() -> None:
    body = meal_scan_body(b"\xff\xd8fake-jpeg")
    assert_luna_compatible(body, expect_vision=True, expect_schema=True)
    schema = body["response_format"]["json_schema"]["schema"]
    required = schema["properties"]["items"]["items"]["required"]
    if required != list(MEAL_ITEM_FIELDS):
        raise AssertionError(f"meal item required fields drifted: {required}")
    totals_required = schema["properties"]["totals"]["required"]
    if totals_required != list(MEAL_TOTAL_FIELDS):
        raise AssertionError(f"meal totals required fields drifted: {totals_required}")


def test_label_scan_payload_is_luna_compatible() -> None:
    body = label_scan_body(b"\xff\xd8fake-jpeg")
    assert_luna_compatible(body, expect_vision=True, expect_schema=True)
    if body["temperature"] != 0:
        raise AssertionError("label fallback should keep temperature 0")
    required = body["response_format"]["json_schema"]["schema"]["required"]
    if required != list(LABEL_FIELDS):
        raise AssertionError(f"label required fields drifted: {required}")


def test_check_in_payload_is_luna_compatible() -> None:
    body = check_in_body()
    assert_luna_compatible(body, expect_vision=False, expect_schema=False)
    if body.get("max_completion_tokens") != 220:
        raise AssertionError("check-in must cap output with max_completion_tokens=220")


def test_parse_scan_payload_from_chat_completion() -> None:
    scan = {
        "items": [
            {
                "name": "Greek yogurt",
                "estimated_portion": "1 cup",
                "grams": 170,
                "calories": 100,
                "protein_g": 17,
                "carbs_g": 6,
                "fat_g": 0.7,
                "sodium_mg": 65,
                "confidence": 0.9,
            }
        ],
        "totals": {
            "calories": 100,
            "protein_g": 17,
            "carbs_g": 6,
            "fat_g": 0.7,
            "sodium_mg": 65,
        },
    }
    fenced = "```json\n" + json.dumps(scan) + "\n```"
    parsed = parse_scan_payload(fenced)
    if parsed["items"][0]["name"] != "Greek yogurt":
        raise AssertionError("failed to parse fenced scan JSON")

    wrapped = "Here you go:\n" + json.dumps(scan) + "\nThanks"
    parsed = parse_scan_payload(wrapped)
    if parsed["totals"]["protein_g"] != 17:
        raise AssertionError("failed to extract JSON object from prose")

    envelope = {
        "id": "chatcmpl-luna-test",
        "object": "chat.completion",
        "model": MODEL,
        "choices": [
            {
                "index": 0,
                "message": {"role": "assistant", "content": json.dumps(scan), "refusal": None},
                "finish_reason": "stop",
            }
        ],
        "usage": {
            "prompt_tokens": 12,
            "completion_tokens": 40,
            "total_tokens": 52,
            "completion_tokens_details": {"reasoning_tokens": 0},
        },
    }
    content = parse_chat_content(envelope)
    parsed = parse_scan_payload(content)
    if len(parsed["items"]) != 1:
        raise AssertionError("failed to parse gpt-6-luna envelope content")


def test_parse_label_payload_from_chat_completion() -> None:
    label = {
        "name": "Whey protein",
        "serving_size_text": "1 scoop (32g)",
        "serving_grams": 32,
        "servings_per_container": 30,
        "calories": 120,
        "protein_g": 24,
        "carbs_g": 3,
        "sugars_g": 1,
        "fiber_g": 0,
        "fat_g": 1.5,
        "saturated_fat_g": 0.5,
        "sodium_mg": 70,
    }
    envelope = {
        "choices": [{"message": {"content": json.dumps(label)}}],
        "usage": {"completion_tokens_details": {"reasoning_tokens": 0}},
    }
    parsed = parse_label_payload(parse_chat_content(envelope))
    missing = [field for field in LABEL_FIELDS if field not in parsed]
    if missing:
        raise AssertionError(f"label payload missing {missing}")
    if parsed["calories"] != 120:
        raise AssertionError("label calories parsed incorrectly")


def test_empty_scan_items_are_still_valid_json() -> None:
    payload = parse_scan_payload(
        json.dumps({"items": [], "totals": {field: 0 for field in MEAL_TOTAL_FIELDS}})
    )
    if payload["items"] != []:
        raise AssertionError("empty items array should parse")


def main() -> int:
    tests = [
        test_repo_has_no_retired_gpt4_model_ids,
        test_swift_helper_pins_luna_and_none,
        test_call_sites_use_shared_helper,
        test_meal_scan_payload_is_luna_compatible,
        test_label_scan_payload_is_luna_compatible,
        test_check_in_payload_is_luna_compatible,
        test_parse_scan_payload_from_chat_completion,
        test_parse_label_payload_from_chat_completion,
        test_empty_scan_items_are_still_valid_json,
    ]
    failed = 0
    for test in tests:
        try:
            test()
            print(f"PASS  {test.__name__}")
        except Exception as exc:  # noqa: BLE001 - report each case
            failed += 1
            print(f"FAIL  {test.__name__}: {exc}")
    print(f"\n{len(tests) - failed} passed, {failed} failed")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
