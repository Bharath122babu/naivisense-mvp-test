"""Opt-in deployment command with bounded, private failure-stage records."""
import argparse
import os
from pathlib import Path
import subprocess
import sys
import threading
from collections import deque
from types import SimpleNamespace

ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'backend'))
from app.log_keeper import configure_logging, log_event


def _run_step(command, *, timeout, cwd, **_):
    # Drain continuously, keeping at most 32 KiB, not an entire build transcript.
    tail=deque(maxlen=8)
    process=subprocess.Popen(command,cwd=cwd,stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
    def drain():
        while chunk:=process.stdout.read(4096):tail.append(chunk)
    reader=threading.Thread(target=drain,daemon=True);reader.start()
    try:process.wait(timeout=timeout)
    except subprocess.TimeoutExpired:
        process.kill();process.wait();reader.join(2)
        raise
    reader.join(2)
    text=b''.join(tail).decode('utf-8',errors='replace').lower()
    # Only fixed reason codes leave memory; raw third-party output can have secrets.
    reason=next((label for marker,label in [
        ('cannot connect','docker_unavailable'),('required variable','missing_configuration'),
        ('unhealthy','unhealthy_service'),('permission denied','permission_denied'),
        ('failed to solve','image_or_build_failure'),('invalid compose','invalid_compose'),
    ] if marker in text),'command_failed')
    return SimpleNamespace(returncode=process.returncode,reason=reason)


def main(argv=None, run=_run_step):
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--env-file',default=str(ROOT/'.env.production'))
    args=parser.parse_args(argv)
    os.environ.setdefault('LOG_DIR',str(ROOT/'.local/logs'))
    configure_logging()
    log_event('DEPLOY_STARTED',component='deployment',dedupe=False)
    base=['docker','compose','--env-file',args.env_file,'-f',str(ROOT/'docker-compose.production.yml')]
    steps=[('configuration',['config','--quiet'],60),
           ('image_build',['build','migrate'],900),
           ('service_start',['up','-d','--wait','--wait-timeout','180'],240)]
    for stage,command,timeout in steps:
        try:
            result=run(base+command,cwd=ROOT,stdout=subprocess.DEVNULL,
                       stderr=subprocess.DEVNULL,timeout=timeout,check=False)
            if result.returncode:
                log_event('DEPLOY_FAILED',component='deployment',stage=stage,
                          exit_code=result.returncode,reason=getattr(result,'reason','command_failed'),dedupe=False)
                return 1
        except (OSError,subprocess.TimeoutExpired) as error:
            log_event('DEPLOY_FAILED',error=error,component='deployment',stage=stage,
                      reason='timed_out' if isinstance(error,subprocess.TimeoutExpired) else 'docker_unavailable',dedupe=False)
            return 1
    log_event('DEPLOY_COMPLETE',component='deployment',dedupe=False)
    return 0


if __name__=='__main__': raise SystemExit(main())
