"""Private durability, restored caches, tenant isolation and atomic failures."""
import asyncio
from contextlib import contextmanager
from types import SimpleNamespace
import pytest
from app import models
from app.db import SessionLocal
from app.errors import AppError
from app.services import blob_storage, jobs, storage
from test_backend import bootstrap

VIDEO = b'\x00\x00\x00\x18ftypisom' + b'synthetic media' * 32


@pytest.fixture
def private_store(monkeypatch):
    cloud = {}; calls = []
    class Blob:
        def put_blob(self, name, source, *, access, content_length, **_):
            assert access == 'private'
            data = source.read(); assert len(data) == content_length
            cloud[name] = data; calls.append(('upload', name))
            return SimpleNamespace(pathname=name)
        @contextmanager
        def stream_blob(self, name, *, access):
            assert access == 'private'; calls.append(('fetch', name))
            if name not in cloud: raise AppError(404, 'NOT_FOUND', 'Media not found')
            data = cloud[name]
            class Download:
                metadata = SimpleNamespace(size=len(data))
                def __iter__(self):
                    for offset in range(0, len(data), 19): yield data[offset:offset + 19]
            yield Download()
        def delete_blob(self, name):
            calls.append(('delete', name)); cloud.pop(name, None)
    @contextmanager
    def client(): yield Blob()
    monkeypatch.setattr(blob_storage, 'enabled', lambda: True)
    monkeypatch.setattr(blob_storage, 'client', client)
    return cloud, calls


def upload(client, family):
    response = client.post('/api/v1/videos', headers=family['P'],
                           data={'title': 'Private test media', 'child_id': family['child']['_id']},
                           files={'video': ('clip.mp4', VIDEO, 'video/mp4')})
    assert response.status_code == 200, response.text
    return response.json()


def test_authorized_media_survives_cache_loss_and_storage_path_change(client, private_store):
    family = bootstrap(client, 'Blob restore'); other = bootstrap(client, 'Blob forbidden')
    cloud, calls = private_store
    video = upload(client, family); url = video['url']; key = url.rsplit('/', 1)[-1]
    cached = storage.media_path('videos', key); assert cached.read_bytes() == VIDEO
    cached.unlink()
    with SessionLocal() as db:
        db.get(models.Video, video['_id']).storage_key = '/previous-host/uploads/videos/' + key
        db.commit()
    # A known object URL from another centre must not cause any cloud request.
    assert client.get(url, headers=other['P']).status_code == 404
    assert not any(kind == 'fetch' for kind, _ in calls)
    response = client.get(url, headers=family['P'] | {'Range': 'bytes=0-7'})
    assert response.status_code == 206 and response.content == VIDEO[:8]
    assert cached.read_bytes() == VIDEO
    assert client.get(url, headers=family['P']).content == VIDEO
    assert sum(kind == 'fetch' for kind, _ in calls) == 1
    assert client.delete('/api/v1/videos/' + video['_id'], headers=family['P']).status_code == 200
    with SessionLocal() as db:
        job = db.query(models.Job).filter_by(dedupe_key='video-delete:' + video['_id']).one().id
    assert asyncio.run(jobs.run_once(job)) is True
    with SessionLocal() as db: assert db.get(models.Job, job).status == 'done'
    assert not cached.exists() and not cloud


def test_failed_cloud_upload_does_not_commit_a_video_and_keeps_cleanup_intent(client, monkeypatch):
    family = bootstrap(client, 'Blob failure')
    monkeypatch.setattr(blob_storage, 'enabled', lambda: True)
    def unavailable(*_):
        raise AppError(503, 'STORAGE_UNAVAILABLE', 'Media storage is temporarily unavailable', retryable=True)
    monkeypatch.setattr(blob_storage, 'upload', unavailable)
    response = client.post('/api/v1/videos', headers=family['P'],
                           data={'title': 'Uncommitted media', 'child_id': family['child']['_id']},
                           files={'video': ('clip.mp4', VIDEO, 'video/mp4')})
    assert response.status_code == 503 and response.json()['error']['retryable'] is True
    with SessionLocal() as db:
        assert db.query(models.Video).filter_by(child_id=family['child']['_id']).count() == 0
        assert db.query(models.Job).filter_by(kind='file_orphan', status='pending').count() > 0


def test_interrupted_cloud_download_never_becomes_a_readable_cache_file(tmp_path, monkeypatch):
    @contextmanager
    def stream(*_, **__):
        class Download:
            metadata = SimpleNamespace(size=32)
            def __iter__(self):
                yield b'partial'
                raise AppError(503, 'STORAGE_UNAVAILABLE', 'Interrupted', retryable=True)
        yield Download()
    @contextmanager
    def client(): yield SimpleNamespace(stream_blob=stream)
    monkeypatch.setattr(blob_storage, 'client', client)
    target = tmp_path / 'videos' / 'cache.mp4'
    with pytest.raises(AppError, match='Interrupted'):
        blob_storage.fetch('videos', target.name, target)
    assert not target.exists() and not list(target.parent.glob('.download-*'))


def test_cloud_transfers_do_not_hold_a_database_connection(client, private_store, monkeypatch):
    from app.db import engine
    family=bootstrap(client,'Short media transaction')
    real_upload=blob_storage.upload
    real_fetch=blob_storage.fetch
    def put(*args,**kwargs):
        assert engine.pool.checkedout()==0
        return real_upload(*args,**kwargs)
    def get(*args,**kwargs):
        assert engine.pool.checkedout()==0
        return real_fetch(*args,**kwargs)
    monkeypatch.setattr(blob_storage,'upload',put)
    monkeypatch.setattr(blob_storage,'fetch',get)
    video=upload(client,family)
    storage.media_path('videos',video['url'].rsplit('/',1)[-1]).unlink()
    assert client.get(video['url'],headers=family['P']).content==VIDEO


def test_permissions_are_rechecked_after_provider_upload(client, private_store, monkeypatch):
    family=bootstrap(client,'Upload reassignment')
    parent=client.post('/api/v1/users/parents',headers=family['H'],json={
        'name':'Replacement guardian','phone':'+919012349876','password':'strongpass123'}).json()
    real_upload=blob_storage.upload
    def changed_access(*args,**kwargs):
        real_upload(*args,**kwargs)
        with SessionLocal() as db:
            db.get(models.Child,family['child']['_id']).parent_id=parent['_id'];db.commit()
    monkeypatch.setattr(blob_storage,'upload',changed_access)
    response=client.post('/api/v1/videos',headers=family['P'],
        data={'title':'Uncommitted upload','child_id':family['child']['_id']},
        files={'video':('clip.mp4',VIDEO,'video/mp4')})
    assert response.status_code==403,response.text
    with SessionLocal() as db:
        assert db.query(models.Video).filter_by(child_id=family['child']['_id']).count()==0
        assert db.query(models.Job).filter_by(kind='file_orphan',status='pending').count()>0


@pytest.mark.parametrize('key',['../escape.mp4','bad\\path.mp4','bad\x00key.mp4','a'*256,'.'])
def test_invalid_media_keys_are_rejected_before_filesystem_or_cloud_access(key):
    with pytest.raises(AppError) as local:
        storage.media_path('videos',key)
    with pytest.raises(AppError) as cloud:
        blob_storage.object_name('videos',key)
    assert local.value.status_code==cloud.value.status_code==404
