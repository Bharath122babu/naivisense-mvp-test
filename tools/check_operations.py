"""Check readiness and verified backup age; optional alerts only on state changes."""
import argparse
import json
import os
import urllib.request
from datetime import datetime,timezone,timedelta
from pathlib import Path


def backup_ready(root,max_age_hours=26,now=None):
    now=now or datetime.now(timezone.utc)
    # A restore receipt is stronger than an export completion marker.
    times=[]
    for receipt in Path(root).glob('*/restore-verified.json'):
        try:
            record=json.loads(receipt.read_text())
            at=datetime.fromisoformat(record['verified_at'])
            created=datetime.fromisoformat(record['backup_created_at'])
            if record['status']=='restored' and at.tzinfo and created.tzinfo and created<=at<=now:
                times.append(min(at,created))
        except (OSError,ValueError,KeyError,TypeError):continue
    return bool(times) and now-max(times)<=timedelta(hours=max_age_hours)


def check(url,backup_root):
    result={'api':'unavailable','backup':'stale','failed_jobs':None}
    try:
        with urllib.request.urlopen(url,timeout=10) as response:
            data=json.load(response)
            if response.status==200 and data.get('status')=='ready':result['api']='ready'
            count=data.get('failed_jobs')
            if isinstance(count,int) and not isinstance(count,bool) and count>=0:result['failed_jobs']=count
            fingerprint=(data.get('compatibility') or {}).get('configuration_fingerprint')
            if isinstance(fingerprint,str) and len(fingerprint)==64:result['configuration_fingerprint']=fingerprint
    except Exception:pass
    if backup_ready(backup_root):result['backup']='verified'
    return result


def record_state(result,state_file,webhook=None,send=None):
    path=Path(state_file)
    try:previous=json.loads(path.read_text())
    except (OSError,ValueError):previous=None
    changed=previous is None or any(previous.get(k)!=result.get(k) for k in ('api','backup','configuration_fingerprint'))
    current=result.get('failed_jobs');prior=(previous or {}).get('failed_jobs')
    increased=isinstance(current,int) and current>(prior if isinstance(prior,int) else 0)
    recovered=isinstance(prior,int) and prior>0 and current==0 and result.get('api')=='ready'
    if previous==result:return False
    if webhook and (changed or increased or recovered):
        body=json.dumps({'service':'NaiviSense','checks':result}).encode()
        request=urllib.request.Request(webhook,data=body,headers={'Content-Type':'application/json'},method='POST')
        with (send or urllib.request.urlopen)(request,timeout=10) as response:
            if not 200<=response.status<300:raise RuntimeError('Operator alert was rejected')
    # Save only after successful delivery so a broken alert destination retries.
    path.parent.mkdir(parents=True,exist_ok=True)
    pending=path.with_suffix('.pending');pending.write_text(json.dumps(result));pending.replace(path)
    return changed or increased or recovered


def healthy(result):
    return result.get('api')=='ready' and result.get('backup')=='verified' and result.get('failed_jobs')==0


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--url',required=True)
    parser.add_argument('--backup-root',required=True)
    parser.add_argument('--state',required=True)
    parser.add_argument('--require-alert',action='store_true',help='Fail if no HTTPS operator alert receiver is configured')
    args=parser.parse_args()
    webhook=os.environ.get('OPERATOR_ALERT_WEBHOOK')
    if args.require_alert:
        from urllib.parse import urlsplit
        target=urlsplit(webhook or '')
        if target.scheme!='https' or not target.hostname or target.username or target.password:
            print('Production monitor requires a configured HTTPS alert receiver');raise SystemExit(2)
    result=check(args.url,args.backup_root)
    try:record_state(result,args.state,webhook)
    except Exception:
        print('Operator alert delivery failed');raise SystemExit(2)
    print(json.dumps(result))
    raise SystemExit(0 if healthy(result) else 1)
