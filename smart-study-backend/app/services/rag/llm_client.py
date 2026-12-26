from __future__ import annotations

import asyncio
import logging
import random
from collections.abc import Awaitable, Callable

import httpx

from app.core.config import get_settings

logger = logging.getLogger(__name__)

SUPPORTED_GEMINI_MODELS: tuple[str, ...] = (
    "gemini-3.5-flash-lite",
    "gemini-3.8-flash",
    "gemini-3.6-flash",
    "gemini-3.5-flash",
    "gemini-2.5-flash",
    "gemini-2.5-pro",
    "gemini-flash-lite-latest",
)

SUPPORTED_OLLAMA_MODELS: tuple[str, ...] = (
    "gemma3:4b",
    "qwen2.5:7b",
)

_RETRYABLE_STATUS_CODES: frozenset[int] = frozenset({429, 502, 503, 504})


class LLMError(Exception):
    pass


class LLMClient:
    """
    Unified async LLM client supporting:
    - Google Gemini (default `gemini-3.5-flash-lite`, multi-key rotation, 404 model fallback)
    - Local Ollama (default `gemma3:4b`)
    - OpenAI-compatible APIs
    Includes exponential backoff + jitter retry for 429 / 5xx / timeout errors.
    """

    def __init__(self) -> None:
        self.settings = get_settings()
        self._key_cursor = 0

    def _next_gemini_key(self) -> str:
        keys = self.settings.allowed_gemini_api_keys
        if not keys:
            raise LLMError("GEMINI_API_KEY is not configured")
        key = keys[self._key_cursor % len(keys)]
        self._key_cursor += 1
        return key

    async def _run_with_retry(
        self,
        operation: Callable[[int], Awaitable[str]],
        label: str,
    ) -> str:
        max_retries = max(0, int(self.settings.llm_max_retries))
        base_delay = max(0.0, float(self.settings.llm_retry_base_delay))
        last_exc: Exception | None = None

        for attempt in range(max_retries + 1):
            try:
                return await operation(attempt)
            except LLMError:
                raise
            except httpx.HTTPStatusError as exc:
                last_exc = exc
                status_code = exc.response.status_code
                if status_code in _RETRYABLE_STATUS_CODES and attempt < max_retries:
                    delay = base_delay * (2 ** attempt) + random.uniform(0.0, 0.25)
                    logger.warning(
                        "%s returned HTTP %d; retrying (%d/%d) in %.2fs",
                        label,
                        status_code,
                        attempt + 1,
                        max_retries,
                        delay,
                    )
                    if delay > 0:
                        await asyncio.sleep(delay)
                    continue
                raise LLMError(f"{label} failed with HTTP {status_code}: {exc}") from exc
            except (httpx.TimeoutException, httpx.ConnectError) as exc:
                last_exc = exc
                if attempt < max_retries:
                    delay = base_delay * (2 ** attempt) + random.uniform(0.0, 0.25)
                    logger.warning(
                        "%s network/timeout error (%s); retrying (%d/%d) in %.2fs",
                        label,
                        exc,
                        attempt + 1,
                        max_retries,
                        delay,
                    )
                    if delay > 0:
                        await asyncio.sleep(delay)
                    continue
                raise LLMError(f"{label} timed out / unreachable: {exc}") from exc
            except Exception as exc:
                raise LLMError(f"{label} request failed: {exc}") from exc

        raise LLMError(f"{label} request failed: {last_exc}")

    async def generate(
        self,
        system_prompt: str,
        user_prompt: str,
        *,
        model_override: str | None = None,
        max_output_tokens: int | None = None,
        disable_thinking: bool = False,
        response_mime_type: str | None = None,
    ) -> str:
        provider = self.settings.llm_provider.lower().strip()
        if provider == "gemini":
            return await self._call_gemini(
                system_prompt,
                user_prompt,
                model_override=model_override,
                max_output_tokens=max_output_tokens,
                disable_thinking=disable_thinking,
                response_mime_type=response_mime_type,
            )
        if provider == "ollama":
            return await self._call_ollama(
                system_prompt,
                user_prompt,
                model_override=model_override,
            )
        if provider == "openai":
            return await self._call_openai_compatible(
                system_prompt,
                user_prompt,
                model_override=model_override,
            )
        raise LLMError("LLM provider is disabled (LLM_PROVIDER=none)")

    async def _call_gemini_model(
        self,
        model: str,
        system_prompt: str,
        user_prompt: str,
        *,
        max_output_tokens: int | None = None,
        disable_thinking: bool = False,
        response_mime_type: str | None = None,
    ) -> str:
        generation_config: dict[str, object] = {"temperature": 0.2}
        if max_output_tokens is not None:
            generation_config["maxOutputTokens"] = max_output_tokens
        if disable_thinking and "2.5-flash" in model.lower():
            generation_config["thinkingConfig"] = {"thinkingBudget": 0}
        if response_mime_type:
            generation_config["responseMimeType"] = response_mime_type
        payload = {
            "systemInstruction": {"parts": [{"text": system_prompt}]},
            "contents": [{"role": "user", "parts": [{"text": user_prompt}]}],
            "generationConfig": generation_config,
        }
        url = (
            f"https://generativelanguage.googleapis.com/v1beta/models/"
            f"{model}:generateContent"
        )

        async def _attempt(_: int) -> str:
            api_key = self._next_gemini_key()
            async with httpx.AsyncClient(timeout=self.settings.llm_timeout_seconds) as client:
                resp = await client.post(url, params={"key": api_key}, json=payload)
                resp.raise_for_status()
                data = resp.json()
                candidates = data.get("candidates") or []
                if not candidates:
                    raise LLMError("Empty candidates from Gemini API")
                parts = (candidates[0].get("content") or {}).get("parts") or []
                text = "".join(p.get("text", "") for p in parts).strip()
                if not text:
                    raise LLMError("Empty text from Gemini API")
                return text

        return await self._run_with_retry(_attempt, f"Gemini({model})")

    async def _call_gemini(
        self,
        system_prompt: str,
        user_prompt: str,
        *,
        model_override: str | None = None,
        max_output_tokens: int | None = None,
        disable_thinking: bool = False,
        response_mime_type: str | None = None,
    ) -> str:
        if not self.settings.allowed_gemini_api_keys:
            raise LLMError("GEMINI_API_KEY is not configured")

        primary_model = (model_override or self.settings.gemini_model).strip()
        fallback_model = self.settings.gemini_fallback_model.strip()

        try:
            return await self._call_gemini_model(
                primary_model,
                system_prompt,
                user_prompt,
                max_output_tokens=max_output_tokens,
                disable_thinking=disable_thinking,
                response_mime_type=response_mime_type,
            )
        except LLMError as exc:
            should_fallback = (
                "HTTP 404" in str(exc)
                and fallback_model
                and fallback_model != primary_model
            )
            if not should_fallback:
                raise
            logger.warning(
                "Gemini model '%s' returned 404; retrying with fallback model '%s'.",
                primary_model,
                fallback_model,
            )
            return await self._call_gemini_model(
                fallback_model,
                system_prompt,
                user_prompt,
                max_output_tokens=max_output_tokens,
                disable_thinking=disable_thinking,
                response_mime_type=response_mime_type,
            )

    async def _call_ollama(
        self,
        system_prompt: str,
        user_prompt: str,
        *,
        model_override: str | None = None,
    ) -> str:
        model = (model_override or self.settings.ollama_model).strip()
        url = f"{self.settings.ollama_base_url.rstrip('/')}/api/chat"
        payload = {
            "model": model,
            "stream": False,
            "messages": [
                {"role": "system", "content": system_prompt},
                {"role": "user", "content": user_prompt},
            ],
        }

        async def _attempt(_: int) -> str:
            async with httpx.AsyncClient(timeout=self.settings.llm_timeout_seconds) as client:
                resp = await client.post(url, json=payload)
                resp.raise_for_status()
                data = resp.json()
                text = (data.get("message") or {}).get("content", "").strip()
                if not text:
                    raise LLMError("Empty response from Ollama")
                return text

        return await self._run_with_retry(_attempt, f"Ollama({model})")

    async def _call_openai_compatible(
        self,
        system_prompt: str,
        user_prompt: str,
        *,
        model_override: str | None = None,
    ) -> str:
        if not self.settings.llm_api_key:
            raise LLMError("LLM_API_KEY is not configured")
        model = (model_override or self.settings.llm_api_model).strip()
        url = f"{self.settings.llm_api_base_url.rstrip('/')}/chat/completions"
        headers = {
            "Authorization": f"Bearer {self.settings.llm_api_key}",
            "Content-Type": "application/json",
        }
        payload = {
            "model": model,
            "temperature": 0.2,
            "messages": [
                {"role": "system", "content": system_prompt},
                {"role": "user", "content": user_prompt},
            ],
        }

        async def _attempt(_: int) -> str:
            async with httpx.AsyncClient(timeout=self.settings.llm_timeout_seconds) as client:
                resp = await client.post(url, headers=headers, json=payload)
                resp.raise_for_status()
                data = resp.json()
                choices = data.get("choices") or []
                if not choices:
                    raise LLMError("Empty response from LLM API")
                text = (choices[0].get("message") or {}).get("content", "").strip()
                if not text:
                    raise LLMError("Empty text from LLM API")
                return text

        return await self._run_with_retry(_attempt, f"OpenAI({model})")
