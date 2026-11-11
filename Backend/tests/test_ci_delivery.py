"""CI identity, signing separation, artifact integrity and promotion failure boundaries."""
import base64
from copy import deepcopy
import hashlib
import json
from pathlib import Path
import sys
from zipfile import ZipFile
import pytest

ROOT=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(ROOT/'tools'))
import ci_gate
import prepare_android_ci as android
import promote_production as promotion
import stage_release
import remote_release
from verify_staging_capacity import response_allowed,virtual_action
from app.schema_version import CURRENT_REVISION

SHA='a'*40


def test_capacity_draft_recovery_uses_a_paced_slot_without_reducing_writes():
    from collections import Counter
    # 250 users, six seconds per action, ten minutes: retain 1,000 staff
    # writes and 25,000 paced actions. Recovery cannot add a startup burst.
    staff=[virtual_action('therapist',turn) for turn in range(100)]
    assert staff[0]=='restore_draft' and staff[1]=='write'
    assert Counter(staff)=={'restore_draft':1,'write':20,'read':79}
    parents=[virtual_action('parent',turn) for turn in range(100)]
    assert Counter(parents)=={'read':100}
    assert len(staff)*50+len(parents)*200==25000
    assert staff.count('write')*50==1000


@pytest.mark.parametrize('kind,status,error,accepted',[
    ('ai',409,{'code':'AI_CONTEXT_CHANGED','retryable':True},True),
    ('ai',409,{'code':'AI_CONTEXT_CHANGED','retryable':False},False),
    ('ai',409,{'code':'EDIT_CONFLICT','retryable':True},False),
    ('ai',409,{'code':'CHILD_AMBIGUOUS','retryable':True},False),
    ('write',409,{'code':'AI_CONTEXT_CHANGED','retryable':True},False),
    ('ai',500,{'code':'AI_CONTEXT_CHANGED','retryable':True},False),
    ('ai',503,{'code':'AI_BUSY','retryable':True},True),
    ('ai',429,{'code':'AI_QUOTA_EXCEEDED','retryable':True},True),
    ('ai',503,{'code':'AI_CONTEXT_CHANGED','retryable':True},False),
    ('read',200,{},True),
    ('read',503,{'code':'SERVER_BUSY','retryable':True},False),
    ('write',503,{'code':'SERVER_BUSY','retryable':True},False),
])
def test_capacity_allows_only_explicit_ai_safety_and_overload_contracts(kind,status,error,accepted):
    assert response_allowed(kind,status,error) is accepted


def evidence():
    return {'id':123,'repository':{'full_name':ci_gate.REPOSITORY},'workflow_id':ci_gate.WORKFLOW_ID,
        'head_sha':SHA,'head_branch':'main','event':'push','status':'completed','conclusion':'success'}


def test_ci_requires_exact_identity_and_all_required_evidence():
    run=evidence();jobs=[{'name':name,'conclusion':'success'} for name in
        (ci_gate.QUALITY_JOB,'Signed Android build','Verify and package APK and complete source ZIP')]
    assert ci_gate.verify_run(run,jobs,SHA,deployment=True)['verified']
    for change in ({'head_sha':'b'*40},{'status':'in_progress'},{'conclusion':'failure'},
                   {'workflow_id':999},{'repository':{'full_name':'other/repo'}},{'head_branch':'feature'}):
        with pytest.raises(ValueError):ci_gate.verify_run({**run,**change},jobs,SHA,deployment=True)
    for rows in ([],jobs[1:],[{**j,'conclusion':'skipped'} for j in jobs],jobs[:1]):
        with pytest.raises(ValueError):ci_gate.verify_run(run,rows,SHA,deployment=True)


def test_merge_rejects_head_or_base_changes_before_mutation():
    pr={'state':'open','base':{'ref':'main','sha':'b'*40},'head':{'sha':SHA,'repo':{'full_name':ci_gate.REPOSITORY}},'draft':False}
    count=0;mutations=[]
    def read(path):
        nonlocal count
        if '/pulls/' in path:
            count+=1
            return pr if count==1 else {**pr,'head':{**pr['head'],'sha':'c'*40}}
        if path.endswith('/actions/runs/123'):return evidence()
        if '/jobs?' in path:return {'jobs':[{'name':ci_gate.QUALITY_JOB,'conclusion':'success'}]}
        if '/compare/' in path:return {'status':'ahead'}
        raise AssertionError(path)
    with pytest.raises(ValueError,match='changed during verification'):
        ci_gate.checked_merge(4,123,execute=True,read=read,run=lambda *a,**k:mutations.append(a))
    assert mutations==[]


@pytest.mark.parametrize('value',['https://localhost/api/v1','https://127.0.0.1/api/v1','https://10.0.0.2/api/v1',
    'https://sb-example.vercel.run/api/v1','https://example.trycloudflare.com/api/v1','http://care.example.com/api/v1',
    'https://user:password@care.example.com/api/v1','https://care.example.com/api/v1?token=private',
    'https://care.example.com:abc/api/v1','https://care.example.com:0/api/v1'])
def test_production_android_refuses_insecure_or_test_targets(value):
    with pytest.raises(ValueError):android.endpoint(value,production=True,api=True)


def test_android_production_never_falls_back_to_mvp_signing(tmp_path):
    env={'RUNNER_TEMP':str(tmp_path),'GITHUB_ENV':str(tmp_path/'github.env'),'ANDROID_PROFILE':'production',
         'PRODUCTION_API_BASE_URL':'https://care.example.com/api/v1','PRODUCTION_SOCKET_URL':'https://care.example.com',
         'MVP_KEYSTORE_BASE64':base64.b64encode(b'test key').decode()}
    with pytest.raises(ValueError,match='configuration is missing'):android.prepare(env)
    assert not (tmp_path/'github.env').exists()
    env.update(PRODUCTION_KEYSTORE_BASE64=base64.b64encode(b'production key').decode(),PRODUCTION_STORE_PASSWORD='private-store',
               PRODUCTION_KEY_PASSWORD='private-key',PRODUCTION_KEY_ALIAS='production',PRODUCTION_CERT_SHA256='c'*64)
    receipt=android.prepare(env);output=(tmp_path/'github.env').read_text()
    assert receipt['application_id']=='com.naivisense.naivisense'
    assert 'NAIVISENSE_OPTIMIZED_TEST_BUILD=false' in output and 'DEBUG_KEYSTORE' not in output
    assert 'private-store' not in output and 'private-key' not in output


@pytest.mark.parametrize('prefix',['','NaiviSense-final/'])
def test_production_archive_verification_rejects_tampering_and_mvp(tmp_path,prefix):
    bundle=tmp_path/'bundle';bundle.mkdir()
    with ZipFile(bundle/'NaiviSense-source.zip','w') as z:
        for path in ('Dockerfile.production','docker-compose.production.yml','tools/promote_production.py','backend/requirements.lock'):z.writestr(prefix+path,'reviewed source')
    with ZipFile(bundle/'NaiviSense.apk','w') as z:
        for path in ('AndroidManifest.xml','classes.dex'):z.writestr(path,'verified APK fixture')
    manifest={'commit':SHA,'profile':'mvp','files':[]}
    for name in ('NaiviSense-source.zip','NaiviSense.apk'):
        content=(bundle/name).read_bytes();manifest['files'].append({'name':name,'bytes':len(content),'sha256':hashlib.sha256(content).hexdigest()})
    receipt=bundle/'release-manifest.json';receipt.write_text(json.dumps(manifest))
    with pytest.raises(ValueError,match='profile'):stage_release.stage(bundle,SHA,tmp_path/'out')
    manifest['profile']='production';receipt.write_text(json.dumps(manifest))
    assert stage_release.stage(bundle,SHA,tmp_path/'out')['source_verified']
    assert (tmp_path/'out'/'Dockerfile.production').read_text()=='reviewed source'
    assert not (tmp_path/'out'/'NaiviSense-final').exists()
    (bundle/'NaiviSense.apk').write_bytes(b'tampered')
    with pytest.raises(ValueError,match='size'):stage_release.stage(bundle,SHA,tmp_path/'other')
    assert not (tmp_path/'other').exists()


def test_remote_extraction_rejects_path_traversal_before_writing(tmp_path):
    source=tmp_path/'source.zip'
    with ZipFile(source,'w') as z:z.writestr('../escape','unsafe')
    checksum=hashlib.sha256(source.read_bytes()).hexdigest()
    with pytest.raises(ValueError,match='Unsafe'):remote_release.unpack(source,tmp_path/'out',checksum)
    assert not (tmp_path/'out').exists() and not (tmp_path/'escape').exists()


@pytest.mark.parametrize('failure',[False,True])
def test_promotion_orders_backup_before_switch_and_restores_failed_candidate(tmp_path,failure):
    env=tmp_path/'production.env'
    env.write_text('PUBLIC_DOMAIN=care.example.com\nBACKUP_ENCRYPTION_KEY='+'b'*64+'\nRELEASE_TAG=old\n')
    old='sha256:'+'1'*64;candidate='sha256:'+'2'*64;switches=[];backups=[]
    def execute(args):
        if args[0:2]==['docker','inspect']:return old
        if args[0:3]==['docker','image','inspect']:return candidate
        if args[0:2]==['docker','run']:return CURRENT_REVISION
        if '--format' in args:raise AssertionError(args)
        if 'ps' in args:return 'c'*64
        if 'build' in args:return ''
        if '-c' in args:
            return CURRENT_REVISION if 'scalar_one' in args[-1] else json.dumps({'status':'ready','revision':CURRENT_REVISION,'release_commit':SHA})
        if 'up' in args:
            assert backups
            path=Path(args[args.index('-f',args.index('-f')+1)+1]);switches.append(json.loads(path.read_text())['services']['api']['image'])
        return ''
    def backup(*a,**k):backups.append(a)
    def probe(*a):
        if failure:raise RuntimeError('injected public health failure')
    if failure:
        with pytest.raises(RuntimeError,match='previous image was restored'):
            promotion.promote(env,'naivisense-production',SHA,execute=execute,create_backup=backup,probe=probe)
        assert switches==[candidate,old] and 'RELEASE_TAG=old' in env.read_text()
        assert not (tmp_path/'last-deployment.json').exists()
    else:
        result=promotion.promote(env,'naivisense-production',SHA,execute=execute,create_backup=backup,probe=probe)
        assert switches==[candidate] and result['image']==candidate
        assert 'RELEASE_TAG='+SHA in env.read_text()


def test_promotion_refuses_schema_change_before_backup_or_build(tmp_path):
    env=tmp_path/'production.env';env.write_text('PUBLIC_DOMAIN=care.example.com\nBACKUP_ENCRYPTION_KEY='+'b'*64+'\n')
    calls=[]
    def execute(args):
        calls.append(args)
        if args[:2]==['docker','inspect']:return 'sha256:'+'1'*64
        if 'ps' in args:return 'c'*64
        return 'old_schema' if '-c' in args else ''
    with pytest.raises(ValueError,match='SCHEMA_MIGRATION_REQUIRED'):
        promotion.promote(env,'naivisense-production',SHA,execute=execute,create_backup=lambda *a,**k:pytest.fail('must not back up or promote an unreviewed schema transition'))
    assert not any('build' in c or 'up' in c for c in calls)


def test_readiness_rejects_a_healthy_response_from_the_wrong_release():
    with pytest.raises(RuntimeError,match='source commit'):
        promotion.readiness([],CURRENT_REVISION,lambda _:json.dumps({'status':'ready','revision':CURRENT_REVISION,'release_commit':'b'*40}),SHA)


def test_health_reports_the_running_release_identity(client,monkeypatch):
    from dataclasses import replace
    import app.main as main
    monkeypatch.setattr(main,'settings',replace(main.settings,release_commit=SHA))
    assert client.get('/health').json()['release_commit']==SHA
    assert client.get('/ready').json()['release_commit']==SHA
