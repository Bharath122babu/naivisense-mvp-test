import importlib.util
import json
import logging
import multiprocessing
import os
from pathlib import Path
import time
from datetime import datetime, timezone

from app.log_keeper import LogKeeper, SafeFormatter, log_event, _recent


def _write_worker(directory):
    handler=LogKeeper(directory,max_bytes=1500,max_files=4)
    handler.setFormatter(SafeFormatter())
    for i in range(12):
        record=logging.LogRecord('naivisense.test',logging.ERROR,'test',1,'ignored',(),None)
        record.event_code='INTERNAL_ERROR';record.safe_fields={'status':500,'sequence':i}
        handler.handle(record)


def test_restart_names_retention_and_concurrent_writes(tmp_path):
    processes=[multiprocessing.get_context('spawn').Process(target=_write_worker,args=(str(tmp_path),)) for _ in range(3)]
    for p in processes:p.start()
    for p in processes:
        p.join(20)
        assert p.exitcode==0
    files=list(tmp_path.glob('LOG-*.txt'))
    assert 1<=len(files)<=4
    for p in files:
        assert p.stat().st_size<=1500
        for line in p.read_text().splitlines():assert json.loads(line)['code']=='INTERNAL_ERROR'
    assert LogKeeper(tmp_path).path!=LogKeeper(tmp_path).path


def test_age_and_safe_diagnostics(tmp_path):
    handler=LogKeeper(tmp_path,max_files=2)
    handler.setFormatter(SafeFormatter())
    old=tmp_path/'LOG-2020-01-01_00-00-00-000000UTC.txt';old.write_text('old')
    os.utime(old,(0,0))
    unrelated=tmp_path/'keep.txt';unrelated.write_text('keep')
    try:raise RuntimeError('SECRET clinical record and password')
    except RuntimeError as error:
        record=logging.LogRecord('uvicorn.error',logging.ERROR,'test',1,'SECRET message',(),(type(error),error,error.__traceback__))
        handler.handle(record)
    assert not old.exists() and unrelated.exists()
    text=handler.path.read_text();assert 'SECRET' not in text
    item=json.loads(text);assert item['exception_type']=='RuntimeError' and item['frames']


def test_repeated_clock_and_equal_mtimes_keep_unique_bounded_files(tmp_path, monkeypatch):
    class FixedClock:
        @staticmethod
        def now(zone):
            return datetime(2026, 10, 2, 0, 0, 0, tzinfo=timezone.utc)
    monkeypatch.setattr('app.log_keeper.datetime', FixedClock)
    handlers = [LogKeeper(tmp_path, max_files=2) for _ in range(4)]
    assert len({h.path for h in handlers}) == 4
    # Equal timestamps must not prevent pruning when the current file sorts first.
    for handler in handlers:
        os.utime(handler.path, (time.time(), time.time()))
    record = logging.LogRecord('test', logging.ERROR, 'test', 1, 'safe', (), None)
    handlers[0].handle(record)
    assert handlers[0].path.exists()
    assert len(list(tmp_path.glob('LOG-*.txt'))) == 2


def test_repeated_failure_gate_is_bounded(caplog):
    _recent.clear()
    with caplog.at_level(logging.ERROR):
        for _ in range(30):log_event('JOB_WORKER_FAILED',error=RuntimeError('SECRET'),component='gate_test')
        for n in range(180):log_event('INTERNAL_ERROR',component=f'test{n}')
    assert len(_recent)<=128
    assert sum(r.message=='JOB_WORKER_FAILED' for r in caplog.records)==1
    assert 'SECRET' not in caplog.text


def test_expected_user_errors_are_not_persisted(client,caplog):
    caplog.clear()
    client.get('/api/v1/children')
    client.post('/api/v1/auth/login',json={'phone':'not-a-phone','password':'wrong'})
    assert not [r for r in caplog.records if hasattr(r,'event_code') and r.levelno>=logging.ERROR]


def test_deployment_failure_stops_and_records_stage(caplog):
    path=Path(__file__).resolve().parents[2]/'tools/deploy_production.py'
    spec=importlib.util.spec_from_file_location('deployment_probe',path)
    module=importlib.util.module_from_spec(spec);spec.loader.exec_module(module)
    calls=[]
    def fail(command,**options):
        calls.append(command)
        assert options['stdout']==options['stderr']  # no unbounded capture
        return type('Result',(),{'returncode':17})()
    with caplog.at_level(logging.ERROR):assert module.main(['--env-file','private.env'],run=fail)==1
    assert len(calls)==1
    record=next(r for r in caplog.records if getattr(r,'event_code',None)=='DEPLOY_FAILED')
    assert record.safe_fields['stage']=='configuration' and record.safe_fields['exit_code']==17


def test_startup_failure_has_custom_code(monkeypatch,caplog):
    from scripts import serve
    import app.config
    def fail():raise RuntimeError('SECRET deployment configuration')
    monkeypatch.setattr(app.config,'get_settings',fail)
    with caplog.at_level(logging.ERROR):
        import pytest
        with pytest.raises(SystemExit) as result:serve.main([])
    assert result.value.code==1
    assert 'SECRET' not in caplog.text
    assert any(getattr(r,'event_code',None)=='SERVER_STARTUP_FAILED' for r in caplog.records)
