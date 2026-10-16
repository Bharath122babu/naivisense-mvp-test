"""Build a signed release against explicit secure endpoints; never deploy."""
import argparse,os,shutil,subprocess
from pathlib import Path
from urllib.parse import urlsplit

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--api-url',required=True);parser.add_argument('--socket-url');parser.add_argument('--bundle',action='store_true');parser.add_argument('--flutter')
    parser.add_argument('--key-properties',type=Path,help='Private signing properties outside the source tree')
    args=parser.parse_args();api=urlsplit(args.api_url);socket=args.socket_url or f'{api.scheme}://{api.netloc}'
    for value in (args.api_url,socket):
        parsed=urlsplit(value)
        if parsed.scheme!='https' or not parsed.hostname or parsed.hostname in {'localhost','127.0.0.1','::1'} or parsed.username or parsed.query or parsed.fragment:parser.error('Release endpoints must be valid HTTPS URLs')
    root=Path(__file__).resolve().parents[1];app=root/'naivisense'
    keys=args.key_properties or Path(os.getenv('NAIVISENSE_KEY_PROPERTIES') or app/'android/key.properties')
    if not keys.is_file():parser.error('Configure private signing properties before building a release')
    if os.getenv('NAIVISENSE_OPTIMIZED_TEST_BUILD')=='true':parser.error('Production build refuses optimized test signing; unset NAIVISENSE_OPTIMIZED_TEST_BUILD')
    env=os.environ.copy();env['NAIVISENSE_KEY_PROPERTIES']=str(keys.resolve())
    flutter=args.flutter or shutil.which('flutter')
    if not flutter:parser.error('Flutter SDK is unavailable; pass --flutter')
    subprocess.run([flutter,'build','appbundle' if args.bundle else 'apk','--release','--no-pub',f'--dart-define=NAIVISENSE_API_BASE_URL={args.api_url}',f'--dart-define=NAIVISENSE_SOCKET_URL={socket}'],cwd=app,env=env,check=True)

if __name__=='__main__':main()
