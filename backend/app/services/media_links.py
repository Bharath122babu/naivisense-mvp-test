"""Short-lived capabilities issued only in already-authorized API responses."""
import hashlib,hmac,re,time
from ..config import get_settings

PATTERN=re.compile(r'^/api/v1/media/(photos|videos|documents|evidence)/[a-f0-9]{24,64}\.[a-z0-9]+$')

def _signature(path,expires):
    key=hashlib.sha256((get_settings().jwt_access_secret+'|media-capability-v1').encode()).digest()
    return hmac.new(key,f'{path}\n{expires}'.encode(),hashlib.sha256).hexdigest()

def signed_url(path):
    if not isinstance(path,str) or not PATTERN.fullmatch(path):return None
    expires=int(time.time())+3600
    return f'{path}?expires={expires}&signature={_signature(path,expires)}'

def valid_link(path,expires,signature):
    return bool(PATTERN.fullmatch(path) and expires and int(time.time())<=expires<=int(time.time())+3600 and isinstance(signature,str) and hmac.compare_digest(signature,_signature(path,expires)))
