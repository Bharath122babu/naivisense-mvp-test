"""Run synthetic capacity probes against a private, disposable local server.

This is a short single-worker SQLite check, not a PostgreSQL/Redis staging soak.
It never reads existing accounts, environment files, uploads or database data.
"""
from pathlib import Path
import os,secrets,socket,subprocess,sys,tempfile,time,json
import httpx

ROOT=Path(__file__).resolve().parents[1]

def main():
    scratch=ROOT/'.local';scratch.mkdir(exist_ok=True)
    temporary=tempfile.TemporaryDirectory(prefix='capacity-synthetic-',dir=scratch)
    folder=Path(temporary.name).resolve()
    assert folder.parent==scratch.resolve()
    with socket.socket() as listener:
        listener.bind(('127.0.0.1',0));port=listener.getsockname()[1]
    origin=f'http://127.0.0.1:{port}'
    env=os.environ.copy();env.update({
        'PYTHONPATH':str(ROOT/'backend'),'ENVIRONMENT':'development','DATABASE_URL':'sqlite:///'+(folder/'synthetic.db').as_posix(),
        'AUTO_CREATE_SCHEMA':'true','UPLOAD_DIR':str(folder/'uploads'),'LOG_DIR':str(folder/'logs'),
        'JWT_ACCESS_SECRET':secrets.token_hex(32),'JWT_REFRESH_SECRET':secrets.token_hex(32),
        'FIELD_ENCRYPTION_KEY':secrets.token_hex(32),'GOOGLE_OAUTH_STATE_SECRET':secrets.token_hex(32),
        'JOBS_ENABLED':'false','API_WORKERS':'1','REDIS_URL':'','GEMINI_API_KEY':'','GOOGLE_CLIENT_ID':'','GOOGLE_CLIENT_SECRET':'',
        'SERVE_FRONTEND':'false','TUNNEL_MODE':'false','PUBLIC_APP_URL':'','RECOVERY_SMTP_HOST':'','RECOVERY_SMTP_USER':'','RECOVERY_SMTP_PASSWORD':'',
        'AUTH_RATE_LIMIT_PER_MINUTE':'10000','RATE_LIMIT_PER_MINUTE':'10000','USER_RATE_LIMIT_PER_MINUTE':'10000','UPLOAD_CONCURRENCY':'16'})
    connections=[];process=None
    report={'environment':'disposable local SQLite, one worker, no Redis','staging_verified':False}
    try:
        with (folder/'server-output.log').open('w') as output:
            process=subprocess.Popen([sys.executable,'-m','scripts.serve','--host','127.0.0.1','--port',str(port)],cwd=ROOT/'backend',env=env,stdout=output,stderr=subprocess.STDOUT,
                creationflags=subprocess.CREATE_NO_WINDOW if os.name=='nt' else 0)
            with httpx.Client(timeout=5) as http:
                for attempt in range(100):
                    try:
                        if http.get(origin+'/health').status_code==200:break
                    except httpx.TransportError:pass
                    if process.poll() is not None:raise RuntimeError('Disposable server failed to start; inspect private probe log')
                    time.sleep(.1)
                else:raise RuntimeError('Disposable server did not become healthy')
                credentials={'phone':'+919876543210','password':'syntheticProbePassword123'}
                response=http.post(origin+'/api/v1/users/center-heads',json={'name':'Synthetic capacity head','center_name':'Synthetic capacity centre',**credentials})
                response.raise_for_status()
                response=http.post(origin+'/api/v1/auth/login',json=credentials);response.raise_for_status();token=response.json()['accessToken']
                for _ in range(300):connections.append(socket.create_connection(('127.0.0.1',port),timeout=5))
                result=http.get(origin+'/health');assert result.status_code==200
                report['idle_tcp_connections']=300;report['health_status_with_300_tcp']=result.status_code
                for connection in connections:connection.close()
                connections.clear()
                for _ in range(16):
                    connection=socket.create_connection(('127.0.0.1',port),timeout=5);connections.append(connection)
                    connection.sendall((f'POST /api/v1/videos HTTP/1.1\r\nHost: 127.0.0.1:{port}\r\nAuthorization: Bearer {token}\r\nContent-Type: multipart/form-data; boundary=synthetic\r\nContent-Length: 1048576\r\n\r\n--synthetic\r\n'+('x'*1024)).encode())
                time.sleep(.5)
                before=time.perf_counter();result=http.post(origin+'/api/v1/auth/login',json=credentials);elapsed=time.perf_counter()-before
                assert result.status_code==200 and elapsed<1,(result.status_code,elapsed)
                report.update(stalled_authenticated_uploads=16,login_status=result.status_code,login_latency_ms=round(elapsed*1000,1))
                for connection in connections:connection.close()
                connections.clear()
                with socket.create_connection(('127.0.0.1',port),timeout=5) as unauthenticated:
                    before=time.perf_counter()
                    unauthenticated.sendall((f'POST /api/v1/videos HTTP/1.1\r\nHost: 127.0.0.1:{port}\r\nContent-Type: multipart/form-data; boundary=synthetic\r\nContent-Length: 1048576\r\n\r\n').encode())
                    first=unauthenticated.recv(4096);assert b'401 Unauthorized' in first
                    report['unauthenticated_upload_rejected_before_body']=True
                    report['unauthenticated_rejection_ms']=round((time.perf_counter()-before)*1000,1)
                env['LOAD_ACCESS_TOKEN']=token
                load=subprocess.run([sys.executable,str(ROOT/'backend/scripts/load_sockets.py'),'--url',origin,'--connections','300','--seconds','10'],cwd=ROOT/'backend',env=env,capture_output=True,text=True,timeout=60,
                    creationflags=subprocess.CREATE_NO_WINDOW if os.name=='nt' else 0)
                if load.returncode:raise RuntimeError('Authenticated socket load probe failed: '+load.stderr[-2000:])
                report['authenticated_socket_probe']=load.stdout.strip()
        path=ROOT/'docs/LOCAL_CAPACITY_PROBE_2026-10-05.json';path.write_text(json.dumps(report,indent=2)+'\n')
        print(json.dumps(report))
    finally:
        for connection in connections:connection.close()
        if process and process.poll() is None:
            process.terminate()
            try:process.wait(timeout=10)
            except subprocess.TimeoutExpired:process.kill();process.wait(timeout=5)
        # Leave failed probe files for diagnosis; remove only this checked path on success.
        if 'authenticated_socket_probe' in report:temporary.cleanup()
        else:temporary._finalizer.detach()

if __name__=='__main__':main()
