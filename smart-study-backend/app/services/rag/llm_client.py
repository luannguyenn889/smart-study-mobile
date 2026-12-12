from __future__ import annotations

import httpx

from app.core.config import get_settings


class LLMError(Exception):
    pass


class LLMClient:
    """Unified async LLM client supporting Ollama or OpenAI-compatible APIs with graceful errors."""

    def __init__(self) -> None:
        self.settings = get_settings()

    async def generate(self, system_prompt: str, user_prompt: str) -> str:
        provider = self.settings.llm_provider.lower().strip()
        if provider == "gemini":
            return await self._call_gemini(system_prompt, user_prompt)
        if provider == "ollama":
            return await self._call_ollama(system_prompt, user_prompt)
        if provider == "openai":
            return await self._call_openai_compatible(system_prompt, user_prompt)
        raise LLMError("LLM provider is disabled (LLM_PROVIDER=none)")

    async def _call_gemini(self, system_prompt: str, user_prompt: str) -> str:
        if not self.settings.gemini_api_key:
            raise LLMError("GEMINI_API_KEY is not configured")

        model = self.settings.gemini_model
        payload = {
            "systemInstruction": {"parts": [{"text": system_prompt}]},
            "contents": [{"role": "user", "parts": [{"text": user_prompt}]}],
            "generationConfig": {"temperature": 0.2},
        }
        url = (
            f"https://generativelanguage.googleapis.com/v1beta/models/"
            f"{model}:generateContent"
        )

        try:
            async with httpx.AsyncClient(timeout=self.settings.llm_timeout_seconds) as client:
                resp = await client.post(
                    url,
                    params={"key": self.settings.gemini_api_key},
                    json=payload,
                )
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
        except LLMError:
            raise
        except Exception as exc:
            raise LLMError(f"Gemini request failed: {exc}") from exc

    async def _call_ollama(self, system_prompt: str, user_prompt: str) -> str:
        url = f"{self.settings.ollama_base_url.rstrip('/')}/api/chat"
        payload = {
            "model": self.settings.ollama_model,
            "stream": False,
            "messages": [
                {"role": "system", "content": system_prompt},
                {"role": "user", "content": user_prompt},
            ],
        }
        try:
            async with httpx.AsyncClient(timeout=self.settings.llm_timeout_seconds) as client:
                resp = await client.post(url, json=payload)
                resp.raise_for_status()
                data = resp.json()
                return (data.get("message") or {}).get("content", "").strip()
        except Exception as exc:
            raise LLMError(f"Ollama request failed: {exc}") from exc

    async def _call_openai_compatible(self, system_prompt: str, user_prompt: str) -> str:
        if not self.settings.llm_api_key:
            raise LLMError("LLM_API_KEY is not configured")
        url = f"{self.settings.llm_api_base_url.rstrip('/')}/chat/completions"
        headers = {
            "Authorization": f"Bearer {self.settings.llm_api_key}",
            "Content-Type": "application/json",
        }
        payload = {
            "model": self.settings.llm_api_model,
            "temperature": 0.2,
            "messages": [
                {"role": "system", "content": system_prompt},
                {"role": "user", "content": user_prompt},
            ],
        }
        try:
            async with httpx.AsyncClient(timeout=self.settings.llm_timeout_seconds) as client:
                resp = await client.post(url, headers=headers, json=payload)
                resp.raise_for_status()
                data = resp.json()
                choices = data.get("choices") or []
                if not choices:
                    raise LLMError("Empty response from LLM API")
                return (choices[0].get("message") or {}).get("content", "").strip()
        except LLMError:
            raise
        except Exception as exc:
            raise LLMError(f"LLM API request failed: {exc}") from exc
