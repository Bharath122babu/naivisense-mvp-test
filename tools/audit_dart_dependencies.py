"""Check hosted Dart lockfile versions against the public OSV API."""
import json
from datetime import datetime,timezone
from pathlib import Path
import httpx
import yaml

ROOT=Path(__file__).resolve().parents[1]

def main():
    packages=yaml.safe_load((ROOT/'naivisense/pubspec.lock').read_text())['packages']
    queries=[{'package':{'name':name,'ecosystem':'Pub'},'version':str(data['version'])} for name,data in packages.items() if data['source']=='hosted']
    with httpx.Client(timeout=30) as client:
        response=client.post('https://api.osv.dev/v1/querybatch',json={'queries':queries})
        response.raise_for_status();results=response.json()['results']
        findings=[]
        for query,result in zip(queries,results,strict=True):
            if result.get('next_page_token'): raise RuntimeError('Paginated result: dependency audit is incomplete')
            if result.get('vulns'): findings.append(query|{'vulnerabilities':result['vulns']})
    report={'checked_at':datetime.now(timezone.utc).isoformat(),'packages_checked':len(queries),'findings':findings,'source':'https://api.osv.dev/v1/querybatch'}
    output=ROOT/'.local/security-dart-audit.json';output.parent.mkdir(exist_ok=True)
    output.write_text(json.dumps(report,indent=2))
    print(f"Dart OSV audit: {len(queries)} packages, {len(findings)} packages with reported vulnerabilities")
    for finding in findings: print(finding['package']['name'],finding['version'],[v['id'] for v in finding['vulnerabilities']])
    raise SystemExit(1 if findings else 0)

if __name__=='__main__':main()
