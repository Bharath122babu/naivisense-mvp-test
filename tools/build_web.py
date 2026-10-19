"""Build the web app and record which source produced the compiled release."""
import hashlib
import json
import os
import shutil
import subprocess
from pathlib import Path
from package_release import ROOT,input_fingerprint


def main():
    sdk=Path.home()/'.naivisense'/'toolchains'/'flutter-sdk'
    if not sdk.is_dir():sdk=ROOT/'.local'/'flutter-sdk'
    bundled=sdk/'bin'/('flutter.bat' if os.name=='nt' else 'flutter')
    flutter=str(bundled) if bundled.is_file() else shutil.which('flutter')
    if not flutter:raise SystemExit('Flutter is required to build the web release')
    before=input_fingerprint()
    env=os.environ.copy();env['FLUTTER_SUPPRESS_ANALYTICS']='true'
    if bundled.is_file():
        # Trust only this bundled checkout for this process, not global Git.
        count=int(env.get('GIT_CONFIG_COUNT','0'))
        env[f'GIT_CONFIG_KEY_{count}']='safe.directory'
        env[f'GIT_CONFIG_VALUE_{count}']=bundled.parents[1].as_posix()
        env['GIT_CONFIG_COUNT']=str(count+1)
    args=[flutter,'build','web','--release','--no-pub','--no-web-resources-cdn']
    wake=env.get('NAIVISENSE_WAKE_URL','')
    if wake:
        from urllib.parse import urlsplit
        endpoint=urlsplit(wake)
        if endpoint.scheme!='https' or not endpoint.hostname or endpoint.username or endpoint.fragment:
            raise SystemExit('NAIVISENSE_WAKE_URL must be a credential-free HTTPS endpoint')
        args.append('--dart-define=NAIVISENSE_WAKE_URL='+wake)
    subprocess.run(args,cwd=ROOT/'naivisense',env=env,check=True)
    if input_fingerprint()!=before:raise SystemExit('Source changed during the build. Build again before packaging.')
    web=ROOT/'naivisense'/'build'/'web'
    with (web/'main.dart.js').open('rb') as source:compiled=hashlib.file_digest(source,'sha256').hexdigest()
    (web/'.build-receipt.json').write_text(json.dumps({'inputs':before,'compiled':compiled,'wake_url':wake}))
    print('Build receipt saved; release packaging can verify source freshness')


if __name__=='__main__':main()
