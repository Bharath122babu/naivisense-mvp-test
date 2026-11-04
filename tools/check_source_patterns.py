"""Limited credential-pattern scan of source distribution text; never print matches."""
import argparse
from datetime import datetime, timezone
import hashlib
import json
from pathlib import Path
import re
from package_release import source_files

ROOT = Path(__file__).resolve().parents[1]
REPORT = ROOT/'docs/verification/SOURCE_PATTERN_SCAN.json'
PATTERNS = {
    'private_key': r'-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----',
    'github_token': r'\b(?:gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{50,})\b',
    'google_api_key': r'\bAIza[A-Za-z0-9_-]{32,}\b',
    'openai_project_key': r'\bsk-proj-[A-Za-z0-9_-]{40,}\b',
    'aws_access_key': r'\bAKIA[A-Z0-9]{16}\b',
}


def scan():
    files, findings = [], []
    for path in source_files():
        rel = path.relative_to(ROOT)
        if ('build' in rel.parts or rel.parts[:2] == ('docs','verification') or
                rel.as_posix() == 'docs/BACKEND_PLAN_EVIDENCE.json' or path.suffix.lower() not in
                {'.py','.dart','.js','.ts','.json','.yml','.yaml','.toml','.md','.example',
                 '.txt','.lock','.sh','.ps1','.bat'}):
            continue
        try:
            text = path.read_text(encoding='utf-8')
        except UnicodeError:
            continue
        files.append(path)
        for name, pattern in PATTERNS.items():
            if re.search(pattern,text):
                findings.append({'path':rel.as_posix(),'category':name})
    identity = hashlib.sha256('\n'.join(path.relative_to(ROOT).as_posix()+':'+
        hashlib.sha256(path.read_bytes()).hexdigest() for path in sorted(files)).encode()).hexdigest()
    return {'recorded_at':datetime.now(timezone.utc).isoformat(),
        'scope':'Limited credential patterns in distribution text; no runtime credentials read; not a complete secret/security audit',
        'files_scanned':len(files),'findings':findings,'source_identity':identity}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--verify',action='store_true')
    args = parser.parse_args()
    report = scan()
    if args.verify:
        saved = json.loads(REPORT.read_text())
        if saved['source_identity'] != report['source_identity']:
            raise SystemExit('Credential-pattern receipt is stale; rerun the source scan')
    else:
        REPORT.parent.mkdir(parents=True,exist_ok=True)
        REPORT.write_text(json.dumps(report,indent=2)+'\n',encoding='utf-8')
    print(json.dumps(report,indent=2))
    raise SystemExit(bool(report['findings']))


if __name__ == '__main__':
    main()
