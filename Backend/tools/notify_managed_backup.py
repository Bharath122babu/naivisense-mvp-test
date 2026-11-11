"""Deduplicate backup incidents in the owner's private GitHub repository."""
import argparse
import json
import re
import subprocess

TITLE='NaiviSense managed backup needs attention'


def api(method,path,payload=None):
    command=['gh','api','--method',method,path]
    if payload is not None:command+=['--input','-']
    response=subprocess.run(command,input=json.dumps(payload) if payload is not None else None,
        capture_output=True,text=True,timeout=45)
    if response.returncode:raise RuntimeError('GitHub incident delivery failed')
    return json.loads(response.stdout)


def notify(repository,run_id,healthy,*,rehearsal=False,incident_number=None,send=api):
    if not re.fullmatch(r'[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+',repository) or not re.fullmatch(r'\d+',run_id):
        raise ValueError('A valid owned repository and workflow run are required')
    title=TITLE+(' (rehearsal)' if rehearsal else '')
    issues=[]
    for page in range(1,11):
        batch=send('GET',f'repos/{repository}/issues?state=open&per_page=100&page={page}');issues.extend(batch)
        if len(batch)<100:break
    else:raise RuntimeError('Incident search exceeded its safe page limit')
    found=[issue for issue in issues if issue.get('title')==title and 'pull_request' not in issue]
    if incident_number is not None:
        if not isinstance(incident_number,int) or incident_number<1:raise ValueError('Invalid incident number')
        known=send('GET',f'repos/{repository}/issues/{incident_number}')
        if known.get('title')!=title or 'pull_request' in known:raise ValueError('Incident identity changed')
        if known.get('state')=='open' and not any(i['number']==incident_number for i in found):found.append(known)
    link=f'https://github.com/{repository}/actions/runs/{run_id}'
    if not healthy:
        if not found:
            issue=send('POST',f'repos/{repository}/issues',{'title':title,
                'body':('Alert delivery rehearsal.\n\n' if rehearsal else '')+
                'The encrypted managed-data backup or isolated restore did not pass. No successful recovery artifact should be assumed.\n\nReview the [workflow run]('+link+'). Provider diagnostics remain encrypted.'})
            return {'delivered':True,'state':'opened','issue':issue['html_url'],'issue_number':issue['number']}
        return {'delivered':True,'state':'already_open','issue':found[0]['html_url'],'issue_number':found[0]['number']}
    for issue in found:
        send('POST',f'repos/{repository}/issues/{issue["number"]}/comments',{'body':'Recovery verified: encrypted backup, isolated PostgreSQL restore and media content verification passed in the [workflow run]('+link+').'})
        closed=send('PATCH',f'repos/{repository}/issues/{issue["number"]}',{'state':'closed','state_reason':'completed'})
        if closed.get('state')!='closed':raise RuntimeError('Incident recovery was not confirmed')
    return {'delivered':True,'state':'recovered' if found else 'healthy','closed':len(found)}


def main():
    parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('--repository',required=True)
    parser.add_argument('--run-id',required=True);parser.add_argument('--status',choices=['success','failure','cancelled'],required=True)
    parser.add_argument('--rehearse',action='store_true');args=parser.parse_args()
    if args.rehearse and args.status=='success':
        opened=notify(args.repository,args.run_id,False,rehearsal=True)
        recovered=notify(args.repository,args.run_id,True,rehearsal=True,incident_number=opened['issue_number'])
        if recovered['state']!='recovered' or not recovered['closed']:raise RuntimeError('Rehearsal recovery was not confirmed')
        print(json.dumps(recovered))
    print(json.dumps(notify(args.repository,args.run_id,args.status=='success')))


if __name__=='__main__':
    try:main()
    except Exception:
        print('Backup incident notification failed; delivery is not verified')
        raise SystemExit(1)
