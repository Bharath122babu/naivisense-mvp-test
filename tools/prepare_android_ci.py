"""Prepare isolated CI signing; production never falls back to a test identity."""
import base64
import ipaddress
import os
from pathlib import Path
import re
from urllib.parse import urlsplit


def endpoint(value,*,production=False,api=False):
    parsed=urlsplit(value)
    host=(parsed.hostname or '').lower()
    if parsed.scheme!='https' or not host or parsed.username or parsed.password or parsed.query or parsed.fragment:
        raise ValueError('Android endpoints require explicit HTTPS origins without credentials')
    try:port=parsed.port
    except ValueError:raise ValueError('Invalid Android endpoint port') from None
    if port is not None and not 1<=port<=65535:raise ValueError('Invalid Android endpoint port')
    if parsed.path.rstrip('/')!=('/api/v1' if api else ''):
        raise ValueError('Android endpoint path does not match its API/socket purpose')
    if host in {'localhost','::1'}:raise ValueError('Local Android endpoints are not releasable')
    try:
        if not ipaddress.ip_address(host).is_global:raise ValueError('Private Android endpoints are not releasable')
    except ValueError:
        if re.fullmatch(r'[0-9.]+',host) or ':' in host:raise ValueError('Invalid or private endpoint address')
    if production and (host.endswith(('.vercel.run','.trycloudflare.com','.test','.invalid','.example')) or host in {'example.com','example.org','example.net'}):
        raise ValueError('Production refuses sandbox, tunnel and placeholder endpoints')
    return value.rstrip('/')


def property_value(value):
    result=[]
    for char in value:
        if ord(char)>126:
            encoded=char.encode('utf-16-be')
            result.extend('\\u'+encoded[i:i+2].hex() for i in range(0,len(encoded),2))
        elif char in '\\:=#! ':result.append('\\'+char)
        else:result.append({'\n':'\\n','\r':'\\r','\t':'\\t'}.get(char,char))
    return ''.join(result)


def prepare(env):
    profile=env.get('ANDROID_PROFILE','mvp')
    if profile not in {'mvp','production'}:raise ValueError('Unknown Android profile')
    production=profile=='production'
    prefix='PRODUCTION' if production else 'MVP'
    api=endpoint(env.get(prefix+'_API_BASE_URL',''),production=production,api=True)
    socket=endpoint(env.get(prefix+'_SOCKET_URL',''),production=production)
    required=[prefix+'_KEYSTORE_BASE64']
    if production:required+=['PRODUCTION_STORE_PASSWORD','PRODUCTION_KEY_PASSWORD','PRODUCTION_KEY_ALIAS','PRODUCTION_CERT_SHA256']
    if any(not env.get(key) for key in required):raise ValueError('Required '+profile+' signing configuration is missing')
    encoded=env[required[0]]
    if len(encoded)>4*1024*1024:raise ValueError('Signing file exceeds its bound')
    try:key=base64.b64decode(encoded,validate=True)
    except ValueError:raise ValueError('Signing file is not valid base64') from None
    if not key:raise ValueError('Signing file is empty')
    temp=Path(env['RUNNER_TEMP']).resolve();temp.mkdir(parents=True,exist_ok=True)
    store=temp/(profile+'-signing.keystore');store.write_bytes(key);store.chmod(0o600)
    wake='' if production else env.get('MVP_WAKE_URL','')
    if wake:
        parsed=urlsplit(wake)
        if parsed.scheme!='https' or not parsed.hostname or parsed.username or parsed.password or parsed.query or parsed.fragment:
            raise ValueError('MVP wake endpoint must be an explicit HTTPS URL')
    outputs={'ANDROID_API_BASE_URL':api,'ANDROID_SOCKET_URL':socket,'ANDROID_WAKE_URL':wake,
             'ANDROID_EXPECTED_APP_ID':'com.naivisense.naivisense'+('' if production else '.debug')}
    if production:
        cert=env['PRODUCTION_CERT_SHA256'].replace(':','').lower()
        if not re.fullmatch('[0-9a-f]{64}',cert):raise ValueError('Production certificate fingerprint must be SHA-256')
        properties=temp/'production-key.properties'
        entries={'storeFile':store.as_posix(),'storePassword':env['PRODUCTION_STORE_PASSWORD'],
                 'keyPassword':env['PRODUCTION_KEY_PASSWORD'],'keyAlias':env['PRODUCTION_KEY_ALIAS']}
        properties.write_text(''.join(k+'='+property_value(v)+'\n' for k,v in entries.items()),encoding='ascii');properties.chmod(0o600)
        outputs.update(NAIVISENSE_KEY_PROPERTIES=str(properties),NAIVISENSE_OPTIMIZED_TEST_BUILD='false',ANDROID_EXPECTED_CERT=cert,ANDROID_CERT_ALGORITHM='SHA-256')
    else:
        outputs.update(NAIVISENSE_DEBUG_KEYSTORE=str(store),NAIVISENSE_OPTIMIZED_TEST_BUILD='true',
                       ANDROID_EXPECTED_CERT='04cb9db5ca9198cdeeff0a9892fefa19b08265a9',ANDROID_CERT_ALGORITHM='SHA-1')
    if any('\n' in v or '\r' in v for v in outputs.values()):raise ValueError('Unsafe CI output')
    with Path(env['GITHUB_ENV']).open('a',encoding='utf-8') as output:
        output.write(''.join(k+'='+v+'\n' for k,v in outputs.items()))
    return {'profile':profile,'application_id':outputs['ANDROID_EXPECTED_APP_ID'],'prepared':True}


if __name__=='__main__':
    import json
    try:print(json.dumps(prepare(os.environ)))
    except (ValueError,KeyError,OSError):
        print('Android signing/endpoint preflight failed; check the selected profile configuration. No test fallback is permitted.')
        raise SystemExit(1)
