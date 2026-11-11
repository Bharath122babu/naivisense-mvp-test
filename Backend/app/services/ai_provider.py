"""Explicit generation routing. No automatic fallback, racing or shadow calls."""
import json
from ..config import get_settings
from ..errors import AppError
from .ai_limits import provider_slot
from .gemini import GeminiClient,_check_status
from .provider_http import request_json

PROVIDERS={'deepseek':('https://api.deepseek.com/chat/completions','deepseek_api_key','deepseek_model'),
           'mimo':('https://api.xiaomimimo.com/v1/chat/completions','mimo_api_key','mimo_model')}


def configuration(settings=None):
    settings=settings or get_settings()
    name=settings.ai_generation_provider
    if name=='gemini':key,model=settings.gemini_api_key,settings.gemini_model
    elif name in PROVIDERS:
        _,key_field,model_field=PROVIDERS[name]
        key,model=getattr(settings,key_field),getattr(settings,model_field)
    else:raise AppError(503,'AI_PROVIDER_UNAVAILABLE','Select a supported AI generation provider')
    approved=name in {p.strip() for p in settings.ai_approved_providers.split(',')}
    return {'provider':name,'model':model,'configured':bool(key and model and approved)}


class CompatibleClient:
    def __init__(self,provider):
        settings=get_settings();self.provider=provider
        self.url,key_field,model_field=PROVIDERS[provider]
        self.api_key=getattr(settings,key_field);self.model=getattr(settings,model_field);self.usage={}

    def _generate(self,system,prompt,*,structured,temperature=None,timeout=45.0):
        if not self.api_key or not self.model:
            raise AppError(503,'AI_NOT_CONFIGURED','The selected AI provider needs an API key and model configuration')
        body={'model':self.model,'messages':[{'role':'system','content':system},{'role':'user','content':prompt}],
              'max_tokens':8192 if structured else 4096,'stream':False}
        if self.provider=='mimo':
            body['max_completion_tokens']=body.pop('max_tokens')
            body['thinking']={'type':'disabled'}
        if structured:body['response_format']={'type':'json_object'}
        if temperature is not None:
            if not 0<=float(temperature)<=(1.5 if self.provider=='mimo' else 2):
                raise AppError(422,'VALIDATION_ERROR','Invalid generation temperature')
            body['temperature']=float(temperature)
        headers={'Content-Type':'application/json'}
        headers['api-key' if self.provider=='mimo' else 'Authorization']=self.api_key if self.provider=='mimo' else 'Bearer '+self.api_key
        with provider_slot():status,data=request_json(self.url,headers,body,timeout)
        _check_status(status)
        try:
            choice=data['choices'][0];message=choice['message']
            if choice.get('finish_reason')!='stop' or message.get('refusal'):
                raise AppError(502,'AI_INCOMPLETE_RESPONSE','AI refused or did not complete this response; no result was accepted')
            text=message['content']
            if not isinstance(text,str) or not text.strip():raise ValueError('empty')
            usage=data.get('usage') or {}
            self.usage={'promptTokenCount':int(usage.get('prompt_tokens',0)),
                        'candidatesTokenCount':int(usage.get('completion_tokens',0))}
            result=json.loads(text) if structured else text
            if structured and not isinstance(result,dict):raise ValueError('object required')
            return result
        except (TypeError,ValueError,KeyError,IndexError):
            raise AppError(502,'AI_UPSTREAM_ERROR','AI provider returned an invalid response',retryable=True) from None

    def generate_json(self,system,prompt,**kwargs):return self._generate(system,prompt,structured=True,**kwargs)
    def generate_text(self,system,prompt,**kwargs):return self._generate(system,prompt,structured=False,**kwargs)


def GenerationClient():
    selected=configuration()
    if selected['provider'] not in {p.strip() for p in get_settings().ai_approved_providers.split(',')}:
        raise AppError(503,'AI_PROVIDER_NOT_APPROVED','This AI provider has not been enabled for data processing')
    return GeminiClient() if selected['provider']=='gemini' else CompatibleClient(selected['provider'])
