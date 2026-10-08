"""Explicit staging load check: authenticated sockets and HTTP latency.

Use --url and set LOAD_ACCESS_TOKEN to a disposable staging user's token.
Never run against a patient-bearing production environment.
"""
import argparse,asyncio,os,time,statistics
import httpx,socketio

async def run(args):
    token=os.environ.get('LOAD_ACCESS_TOKEN')
    if not token:raise SystemExit('Set LOAD_ACCESS_TOKEN for a disposable test account')
    clients=[];limit=asyncio.Semaphore(25)
    async def connect():
        async with limit:
            client=socketio.AsyncClient(reconnection=False)
            clients.append(client);await client.connect(args.url,auth={'token':token},transports=['websocket'],wait_timeout=15)
    latencies=[]
    try:
        await asyncio.gather(*(connect() for _ in range(args.connections)))
        until=time.monotonic()+args.seconds
        async with httpx.AsyncClient(timeout=5) as http:
            while time.monotonic()<until:
                before=time.perf_counter();response=await http.get(args.url.rstrip('/')+'/health');response.raise_for_status();latencies.append((time.perf_counter()-before)*1000);await asyncio.sleep(1)
        connected=sum(client.connected for client in clients)
        p95=sorted(latencies)[max(0,int(len(latencies)*.95)-1)]
        print(f'connected={connected}/{args.connections} health_samples={len(latencies)} p95_ms={p95:.1f}')
        if connected!=args.connections or p95>=500:raise SystemExit(1)
    finally:await asyncio.gather(*(client.disconnect() for client in clients),return_exceptions=True)

def main():
    parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('--url',required=True);parser.add_argument('--connections',type=int,default=300);parser.add_argument('--seconds',type=int,default=600);args=parser.parse_args()
    if not 1<=args.connections<=2000 or not 1<=args.seconds<=3600:parser.error('Use 1–2000 connections and 1–3600 seconds')
    asyncio.run(run(args))

if __name__=='__main__':main()
