"""Store a downloaded Web OAuth client in the private team-test environment."""
import argparse,json
from pathlib import Path
from urllib.parse import urlsplit
from dotenv import set_key


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--client-json',type=Path,required=True)
    parser.add_argument('--data-dir',type=Path,required=True)
    parser.add_argument('--expected-project',default='project1-510921')
    args=parser.parse_args()
    data=args.data_dir.resolve()
    payload=json.loads(args.client_json.read_text(encoding='utf-8-sig'))
    client=payload.get('web')
    if not client or not client.get('client_secret') or not client.get('client_id'):
        raise SystemExit('A Web application OAuth client JSON with client secret is required; Android JSON is not a backend credential.')
    if client.get('project_id')!=args.expected_project:raise SystemExit('The Web client must belong to the Android client project.')
    origin=(data/'PUBLIC_URL.txt').read_text().strip().rstrip('/')
    if urlsplit(origin).scheme!='https':raise SystemExit('Public test callback requires HTTPS.')
    redirect=origin+'/api/v1/google/callback'
    if redirect not in client.get('redirect_uris',[]):raise SystemExit('Register this exact authorized redirect URI in Google Cloud: '+redirect)
    env=data/'.env'
    env.touch(exist_ok=True)
    for key,value in {'GOOGLE_CLIENT_ID':client['client_id'],'GOOGLE_CLIENT_SECRET':client['client_secret'],'GOOGLE_REDIRECT_URI':redirect}.items():
        set_key(str(env),key,value)
    print(json.dumps({'configured':True,'project':client['project_id'],'callback':redirect,'secret_output':False}))


if __name__=='__main__':main()
