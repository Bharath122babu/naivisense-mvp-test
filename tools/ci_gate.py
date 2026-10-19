"""Verify exact-commit CI before a merge or deployment; never override GitHub policy."""
import argparse
import json
import re
import subprocess

REPOSITORY='Bharath122babu/naivisense-mvp-test'
WORKFLOW_ID=386022778
QUALITY_JOB='CI quality gate'


def api(path):
    result=subprocess.run(['gh','api',path],capture_output=True,text=True,timeout=60)
    if result.returncode:raise RuntimeError('GitHub verification request failed; check authenticated repository access')
    return json.loads(result.stdout)


def verify_run(run,jobs,commit,*,deployment=False):
    if not re.fullmatch('[0-9a-f]{40}',commit):raise ValueError('A full commit SHA is required')
    if run.get('repository',{}).get('full_name')!=REPOSITORY or run.get('workflow_id')!=WORKFLOW_ID:
        raise ValueError('CI belongs to a different repository or workflow')
    if run.get('head_sha')!=commit or run.get('status')!='completed' or run.get('conclusion')!='success':
        raise ValueError('This exact commit has not completed successful CI')
    if run.get('event') not in {'push','pull_request','workflow_dispatch'}:
        raise ValueError('Unsupported CI trigger')
    names=[job for job in jobs if job.get('name')==QUALITY_JOB]
    if len(names)!=1 or names[0].get('conclusion')!='success':
        raise ValueError('The mandatory CI quality gate did not pass')
    if deployment:
        if run.get('head_branch')!='main' or run.get('event') not in {'push','workflow_dispatch'}:
            raise ValueError('Deployments require successful CI on main')
        required={'Signed Android build','Verify and package APK and complete source ZIP'}
        if not required.issubset({j.get('name') for j in jobs if j.get('conclusion')=='success'}):
            raise ValueError('Android signing or verified packaging did not pass')
    return {'commit':commit,'run_id':run['id'],'verified':True}


def verify(run_id,commit,*,deployment=False,read=api):
    if not str(run_id).isdigit():raise ValueError('A numeric workflow run ID is required')
    run=read(f'repos/{REPOSITORY}/actions/runs/{run_id}')
    if run.get('id')!=int(run_id):raise ValueError('Unexpected workflow run identity')
    jobs=[];page=1
    while True:
        rows=read(f'repos/{REPOSITORY}/actions/runs/{run_id}/jobs?per_page=100&page={page}').get('jobs',[])
        jobs.extend(rows)
        if len(rows)<100:break
        page+=1
        if page>10:raise ValueError('CI job inventory exceeded the verification bound')
    return verify_run(run,jobs,commit,deployment=deployment),run


def checked_merge(pr_number,run_id,*,execute=False,read=api,run=subprocess.run):
    if not str(pr_number).isdigit():raise ValueError('A numeric pull request number is required')
    path=f'repos/{REPOSITORY}/pulls/{pr_number}'
    pr=read(path)
    if pr.get('state')!='open' or pr.get('base',{}).get('ref')!='main' or pr.get('head',{}).get('repo',{}).get('full_name')!=REPOSITORY:
        raise ValueError('Only an open repository-owned pull request targeting main can be merged')
    head=pr['head']['sha'];base=pr['base']['sha']
    receipt,evidence=verify(run_id,head,read=read)
    if evidence.get('event')=='pull_request':
        matching=[p for p in evidence.get('pull_requests',[]) if p.get('number')==int(pr_number)
                  and p.get('head',{}).get('sha')==head and p.get('base',{}).get('sha')==base]
        if not matching:raise ValueError('PR CI does not match the current head and main base; rerun CI')
    else:
        comparison=read(f'repos/{REPOSITORY}/compare/{base}...{head}')
        if comparison.get('status') not in {'ahead','identical'}:
            raise ValueError('Main advanced outside this tested branch; update it and rerun CI')
    latest=read(path)
    if latest.get('head',{}).get('sha')!=head or latest.get('base',{}).get('sha')!=base:
        raise ValueError('Pull request changed during verification; retry with fresh CI evidence')
    if execute:
        if latest.get('draft'):
            run(['gh','pr','ready',str(pr_number),'--repo',REPOSITORY],check=True,timeout=60)
        run(['gh','pr','merge',str(pr_number),'--repo',REPOSITORY,'--merge','--match-head-commit',head],check=True,timeout=60)
    return {**receipt,'pull_request':int(pr_number),'merge_requested':execute}


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    sub=parser.add_subparsers(dest='command',required=True)
    check=sub.add_parser('verify');check.add_argument('--run-id',required=True);check.add_argument('--commit',required=True);check.add_argument('--deployment',action='store_true')
    merge=sub.add_parser('merge');merge.add_argument('--pr',required=True);merge.add_argument('--run-id',required=True);merge.add_argument('--execute',action='store_true')
    args=parser.parse_args()
    try:
        result=checked_merge(args.pr,args.run_id,execute=args.execute) if args.command=='merge' else verify(args.run_id,args.commit,deployment=args.deployment)[0]
        print(json.dumps(result))
    except (ValueError,RuntimeError,subprocess.SubprocessError) as error:
        print(str(error) if isinstance(error,(ValueError,RuntimeError)) else 'GitHub operation failed; no policy bypass was attempted')
        raise SystemExit(1)


if __name__=='__main__':main()
