"""Create a platform administrator in the existing local preview database."""
import argparse,json,os,subprocess
from pathlib import Path

ROOT=Path(__file__).resolve().parents[1]

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    for name in ('name','phone','email'):parser.add_argument('--'+name,required=True)
    args=parser.parse_args()
    local=ROOT/'.local';database=local/'naivisense.db';secrets_path=local/'dev_secrets.json'
    python=ROOT/'.venv-local'/('Scripts/python.exe' if os.name=='nt' else 'bin/python')
    if not all(path.is_file() for path in (database,secrets_path,python)):
        raise SystemExit('Start the local preview once before creating its administrator.')
    credentials=json.loads(secrets_path.read_text())
    env=os.environ.copy();env.update({'ENVIRONMENT':'development','DATABASE_URL':'sqlite:///'+database.as_posix(),
        'AUTO_CREATE_SCHEMA':'false','LOG_DIR':str(local/'logs'),'JWT_ACCESS_SECRET':credentials['access'],
        'JWT_REFRESH_SECRET':credentials['refresh'],'FIELD_ENCRYPTION_KEY':credentials['field'],
        'GOOGLE_OAUTH_STATE_SECRET':credentials['oauth']})
    command=[str(python),'-m','scripts.create_platform_admin','--name',args.name,'--phone',args.phone,'--email',args.email]
    return subprocess.call(command,cwd=ROOT/'backend',env=env)

if __name__=='__main__':raise SystemExit(main())
