"""Failure alerts must deduplicate and failed deliveries must stay failures."""
import importlib.util
from pathlib import Path
import pytest

ROOT=Path(__file__).resolve().parents[2]
spec=importlib.util.spec_from_file_location('backup_alerts',ROOT/'tools/notify_managed_backup.py')
alerts=importlib.util.module_from_spec(spec);spec.loader.exec_module(alerts)


def test_incident_opens_once_and_closes_only_after_verified_recovery():
    issues=[];calls=[]
    def send(method,path,payload=None):
        calls.append((method,path,payload))
        if method=='GET':return [i for i in issues if i.get('state')!='closed']
        if method=='POST' and path.endswith('/issues'):
            issue={**payload,'number':7,'html_url':'https://github.com/owner/app/issues/7'};issues.append(issue);return issue
        if method=='PATCH':issues[0].update(payload);return issues[0]
        return {}
    first=alerts.notify('owner/app','123',False,send=send)
    second=alerts.notify('owner/app','124',False,send=send)
    assert first['state']=='opened' and second['state']=='already_open' and len(issues)==1
    recovered=alerts.notify('owner/app','125',True,send=send)
    assert recovered['state']=='recovered' and issues[0]['state']=='closed'
    assert any(path.endswith('/comments') for _,path,_ in calls)


def test_failed_incident_delivery_is_never_reported_successful():
    def unavailable(*_):raise RuntimeError('Synthetic provider failure')
    with pytest.raises(RuntimeError,match='Synthetic provider failure'):
        alerts.notify('owner/app','123',False,send=unavailable)


def test_rehearsal_does_not_close_real_incidents():
    real={'title':alerts.TITLE,'number':9,'html_url':'https://github.com/owner/app/issues/9'}
    calls=[]
    def send(method,path,payload=None):calls.append(method);return [real]
    result=alerts.notify('owner/app','123',True,rehearsal=True,send=send)
    assert result['closed']==0 and calls==['GET']


def test_rehearsal_handles_eventually_consistent_issue_listing():
    issue={'title':alerts.TITLE+' (rehearsal)','number':7,'state':'open','html_url':'https://github.com/owner/app/issues/7'}
    calls=[]
    def send(method,path,payload=None):
        calls.append((method,path))
        if method=='GET' and '?' in path:return []
        if method=='GET':return issue
        if method=='PATCH':issue.update(payload);return issue
        return {}
    result=alerts.notify('owner/app','125',True,rehearsal=True,incident_number=7,send=send)
    assert result['state']=='recovered' and issue['state']=='closed'
