from __future__ import annotations
import json
import httpx
from ..config import get_settings
from ..errors import AppError
from .ai_limits import provider_slot


BASE="https://generativelanguage.googleapis.com/v1beta"

def _check_status(status):
    if status in {401,403}:raise AppError(503,'AI_AUTH_ERROR','AI provider authentication failed. Contact your centre administrator.')
    if status==429:raise AppError(429,'AI_PROVIDER_QUOTA','The AI provider usage limit was reached. Please try later.',retryable=True)
    if status==404:raise AppError(503,'AI_MODEL_UNAVAILABLE','The configured AI model is unavailable. Contact your administrator.')
    if status>=400:raise AppError(502,'AI_UPSTREAM_ERROR','AI provider request failed.',retryable=status>=500)


class GeminiClient:
    def __init__(self, api_key:str|None=None, model:str|None=None):
        s = get_settings()
        self.api_key=api_key or s.gemini_api_key
        self.model=model or s.gemini_model
        self.usage={}
    def _key(self):
        if not self.api_key: raise AppError(503,"AI_NOT_CONFIGURED","Gemini API key is not configured")
        return self.api_key
    def generate_json(self, system:str, prompt:str, *, temperature:float|None=None, timeout:float=45.0) -> dict:
        url=f"{BASE}/models/{self.model}:generateContent"
        generation_config={"responseMimeType":"application/json","maxOutputTokens":8192}
        if temperature is not None:
            if not 0.0 <= float(temperature) <= 2.0:
                raise AppError(422,"VALIDATION_ERROR","temperature must be between 0 and 2")
            generation_config["temperature"]=float(temperature)
        payload={
            "systemInstruction":{"parts":[{"text":system}]},
            "contents":[{"role":"user","parts":[{"text":prompt}]}],
            "generationConfig":generation_config,
        }
        try:
            with provider_slot(), httpx.Client(timeout=timeout) as c:
                r=c.post(url,headers={"x-goog-api-key":self._key(),"Content-Type":"application/json"},json=payload)
                _check_status(r.status_code)
                data=r.json(); self.usage=data.get('usageMetadata') or {};text=data["candidates"][0]["content"]["parts"][0]["text"]
                return json.loads(text)
        except httpx.TimeoutException: raise AppError(504,'AI_TIMEOUT','AI did not respond in time. Please retry.',retryable=True)
        except AppError: raise
        except (httpx.HTTPError,KeyError,ValueError,json.JSONDecodeError):
            raise AppError(502,"AI_UPSTREAM_ERROR","Gemini returned an invalid response",retryable=True)
    def generate_text(self, system:str, prompt:str, *, temperature:float|None=None, timeout:float=45.0) -> str:
        url=f"{BASE}/models/{self.model}:generateContent"
        generation_config={"maxOutputTokens":4096}
        if temperature is not None:
            if not 0.0 <= float(temperature) <= 2.0:
                raise AppError(422,"VALIDATION_ERROR","temperature must be between 0 and 2")
            generation_config["temperature"]=float(temperature)
        payload={"systemInstruction":{"parts":[{"text":system}]},"contents":[{"role":"user","parts":[{"text":prompt}]}]}
        if generation_config: payload["generationConfig"]=generation_config
        try:
            with provider_slot(), httpx.Client(timeout=timeout) as c:
                r=c.post(url,headers={"x-goog-api-key":self._key(),"Content-Type":"application/json"},json=payload)
                _check_status(r.status_code)
                data=r.json();self.usage=data.get('usageMetadata') or {}
                return data["candidates"][0]["content"]["parts"][0]["text"]
        except httpx.TimeoutException: raise AppError(504,'AI_TIMEOUT','AI did not respond in time. Please retry.',retryable=True)
        except AppError: raise
        except Exception: raise AppError(502,"AI_UPSTREAM_ERROR","Gemini returned an invalid response",retryable=True)
    def embed(self, text:str, timeout:float=30.0) -> list[float]:
        s = get_settings()
        model=s.gemini_embedding_model
        url=f"{BASE}/models/{model}:embedContent"
        payload={"model":f"models/{model}","content":{"parts":[{"text":text}]},"output_dimensionality":s.gemini_embedding_dimensions}
        try:
            with provider_slot(), httpx.Client(timeout=timeout) as c:
                r=c.post(url,headers={"x-goog-api-key":self._key(),"Content-Type":"application/json"},json=payload)
                _check_status(r.status_code)
                data=r.json(); emb=data.get("embedding") or (data.get("embeddings") or [{}])[0]
                vals=emb.get("values") if isinstance(emb,dict) else None
                if not isinstance(vals,list): raise ValueError("missing embedding")
                return [float(x) for x in vals]
        except httpx.TimeoutException: raise AppError(504,'AI_TIMEOUT','AI did not respond in time. Please retry.',retryable=True)
        except AppError: raise
        except Exception: raise AppError(502,"EMBEDDING_UPSTREAM_ERROR","Gemini returned an invalid embedding",retryable=True)
