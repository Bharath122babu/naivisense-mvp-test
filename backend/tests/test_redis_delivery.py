"""Real broker transport check; revoked sockets are rejected by each recipient."""
import asyncio
import os
import secrets
from unittest.mock import AsyncMock
import pytest
import socketio
from socketio.async_manager import AsyncManager
from app.realtime import AuthorizedRedisManager
from app import realtime
from test_backend import register_center

@pytest.mark.skipif(not os.environ.get('NAIVISENSE_TEST_REDIS_URL'),reason='Requires real Redis (postgres-business CI)')
def test_cross_worker_delivery_revalidates_remote_connections(client,monkeypatch):
    center=register_center(client,'Redis')
    async def check():
        channel='ns-test-'+secrets.token_hex(8)
        managers=[realtime.broker_manager(os.environ['NAIVISENSE_TEST_REDIS_URL'],channel=channel) for _ in range(2)]
        servers=[socketio.AsyncServer(async_mode='asgi',client_manager=m) for m in managers]
        delivered=AsyncMock()
        monkeypatch.setattr(AsyncManager,'emit',delivered)
        # Participant fixtures stand in for established sockets; transport is
        # a real Redis subscription/publication between separate managers.
        managers[0].get_participants=lambda *args:iter([])
        managers[1].get_participants=lambda *args:iter([('valid','e1'),('revoked','e2')])
        async def saved(sid,*args,**kwargs):return {'token':center['token'] if sid=='valid' else 'revoked-synthetic'}
        servers[1].get_session=saved
        disconnected=AsyncMock()
        # _active disconnects via the application singleton.
        monkeypatch.setattr(realtime.sio,'disconnect',disconnected)
        for m in managers:m.initialize()
        try:
            for _ in range(100):
                await asyncio.sleep(.02)
                if managers[0].redis:
                    subscribers=await managers[0].redis.pubsub_numsub(channel)
                    if subscribers[0][1]==2:break
            else:raise AssertionError('Redis subscribers did not become ready')
            await asyncio.sleep(6)  # Longer than the old five-second read timeout.
            await managers[0].emit('dataChanged',{'centerId':center['id'],'resource':'accounts','revision':1},room='user:'+center['id'])
            for _ in range(100):
                if delivered.await_count and disconnected.await_count:break
                await asyncio.sleep(.02)
            assert delivered.await_count==1
            assert delivered.await_args.kwargs['room']=='valid'
            disconnected.assert_awaited_once_with('revoked')
        finally:
            for m in managers:
                m.thread.cancel()
                await asyncio.gather(m.thread,return_exceptions=True)
                if m.pubsub:await m.pubsub.aclose()
                if m.redis:await m.redis.aclose()
    asyncio.run(check())
