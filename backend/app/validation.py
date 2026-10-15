from __future__ import annotations
import re, math
from datetime import datetime, timezone
from .errors import AppError

PHONE_RE=re.compile(r'^\+?[1-9]\d{9,14}$')
EMAIL_RE=re.compile(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
TIME_RE=re.compile(r'^(?:[01]\d|2[0-3]):[0-5]\d$')

ROLES={"platform_admin","center_head","therapist","lead_therapist","parent","dietician","clinical_psychologist"}
THERAPY_TYPES={"speech","ot","behavior","special_ed","physical","social_skills","sensory_integration","aba"}


def req_str(data:dict,key:str,min_len=1,max_len=10000)->str:
    v=data.get(key)
    if not isinstance(v,str): raise AppError(422,"VALIDATION_ERROR",f"{key} must be a string")
    v=v.strip()
    if len(v)<min_len or len(v)>max_len: raise AppError(422,"VALIDATION_ERROR",f"{key} length must be {min_len}-{max_len}")
    return v

def opt_str(data:dict,key:str,max_len=10000,default=None):
    v=data.get(key,default)
    if v is None: return None
    if not isinstance(v,str): raise AppError(422,"VALIDATION_ERROR",f"{key} must be a string")
    if len(v)>max_len: raise AppError(422,"VALIDATION_ERROR",f"{key} is too long")
    return v.strip()

def ensure_phone(v:str)->str:
    if not isinstance(v,str) or len(v)>40:raise AppError(422,'VALIDATION_ERROR','Invalid phone number')
    value=re.sub(r'[\s()\-]','',v)
    if re.fullmatch(r'[6-9][0-9]{9}',value):value='+91'+value
    elif re.fullmatch(r'91[6-9][0-9]{9}',value):value='+'+value
    if not re.fullmatch(r'\+[1-9][0-9]{9,14}',value):raise AppError(422,'VALIDATION_ERROR','Invalid phone number')
    return value

def ensure_email(v:str|None)->str|None:
    if v in (None,""): return None
    if not isinstance(v,str) or len(v)>254 or not EMAIL_RE.match(v.strip()): raise AppError(422,"VALIDATION_ERROR","Invalid email")
    return v.strip().lower()

def ensure_role(v:str)->str:
    if v not in ROLES: raise AppError(422,"VALIDATION_ERROR","Invalid role")
    return v

def parse_dt(v,field="date") -> datetime:
    if isinstance(v,datetime): dt=v
    elif isinstance(v,str):
        try: dt=datetime.fromisoformat(v.replace('Z','+00:00'))
        except ValueError: raise AppError(422,"VALIDATION_ERROR",f"{field} must be ISO-8601")
    else: raise AppError(422,"VALIDATION_ERROR",f"{field} is required")
    if dt.tzinfo is None: dt=dt.replace(tzinfo=timezone.utc)
    # SQLite drops timezone offsets; normalize before storing or comparing.
    try: return dt.astimezone(timezone.utc)
    except (ValueError,OverflowError): raise AppError(422,"VALIDATION_ERROR",f"{field} must be a valid ISO-8601 instant")

def ensure_list(v,field,max_items=100):
    if v is None: return []
    if not isinstance(v,list) or len(v)>max_items: raise AppError(422,"VALIDATION_ERROR",f"{field} must be a list with at most {max_items} items")
    validate_json(v,field)
    return v

def ensure_dict(v,field):
    if v is None: return {}
    if not isinstance(v,dict): raise AppError(422,"VALIDATION_ERROR",f"{field} must be an object")
    validate_json(v,field)
    return v

def validate_json(v,field,depth=0):
    if depth>12:raise AppError(422,"VALIDATION_ERROR",f"{field} is too deeply nested")
    if isinstance(v,str) and len(v)>10000:raise AppError(422,"VALIDATION_ERROR",f"{field} text is too long")
    if isinstance(v,float) and not math.isfinite(v):raise AppError(422,"VALIDATION_ERROR",f"{field} must contain finite numbers")
    if isinstance(v,(list,dict)):
        if len(v)>200:raise AppError(422,"VALIDATION_ERROR",f"{field} has too many entries")
        for item in (v.values() if isinstance(v,dict) else v):validate_json(item,field,depth+1)

def bounded_num(v,field,lo=None,hi=None,integer=False):
    if isinstance(v,bool):raise AppError(422,"VALIDATION_ERROR",f"{field} must be numeric")
    try: n=int(v) if integer else float(v)
    except (TypeError,ValueError,OverflowError): raise AppError(422,"VALIDATION_ERROR",f"{field} must be numeric")
    if not math.isfinite(n) or (integer and float(v)!=n):raise AppError(422,"VALIDATION_ERROR",f"{field} must be a finite {'integer' if integer else 'number'}")
    if lo is not None and n<lo or hi is not None and n>hi: raise AppError(422,"VALIDATION_ERROR",f"{field} out of range")
    return n

def ensure_time(v,field="time"):
    if not isinstance(v,str) or not TIME_RE.match(v): raise AppError(422,"VALIDATION_ERROR",f"{field} must be HH:mm")
    return v
