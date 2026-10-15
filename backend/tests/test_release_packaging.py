"""Distribution boundaries: never include private state or nested old releases."""
import importlib.util
from pathlib import Path
from zipfile import ZipFile

import pytest


def tool(name):
    spec = importlib.util.spec_from_file_location(name, Path(__file__).resolve().parents[2] / 'tools' / f'{name}.py')
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


pack = tool('package_release')
release = tool('release_manifest')


@pytest.mark.parametrize('relative', [
    'backend/data.sqlite3', 'backend/data.db-wal', 'backend/.env',
    'deploy/vercel-demo/.vercel/project.json', 'backend/client_secret_x.json',
    'naivisense/android/key.properties', 'naivisense/build/web/downloads/old.apk',
    'naivisense/build/web/downloads/old.zip', 'naivisense/build/web/.env',
])
def test_distribution_excludes_runtime_and_nested_releases(relative):
    assert not pack.included(pack.ROOT / relative)


def test_source_walk_prunes_state_and_keeps_real_web_and_source(tmp_path):
    names = ['README.md', 'backend/app/main.py', 'naivisense/build/web/main.dart.js',
             'backend/.env', '.local/toolchain/executable', 'naivisense/build/app/file',
             'deploy/vercel-demo/node_modules/example/file', 'naivisense/build/web/downloads/old.zip']
    for name in names:
        path = tmp_path / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text('synthetic fixture')
    assert {p.relative_to(tmp_path).as_posix() for p in pack.source_files(tmp_path)} == {
        'README.md', 'backend/app/main.py', 'naivisense/build/web/main.dart.js'}


@pytest.mark.parametrize('name', ['../outside.py', 'NaiviSense-final/backend/.env',
                                   'NaiviSense-final/backend/live.sqlite',
                                   'NaiviSense-final/naivisense/build/web/old.apk'])
def test_release_manifest_rejects_unsafe_source(tmp_path, name):
    path = tmp_path / 'source.zip'
    with ZipFile(path, 'w') as archive:
        archive.writestr(name, 'synthetic')
    with pytest.raises(ValueError):
        release.check_archive(path, source=True)


def test_release_manifest_accepts_source_but_rejects_non_apk(tmp_path):
    path = tmp_path / 'source.zip'
    with ZipFile(path, 'w') as archive:
        archive.writestr('NaiviSense-final/backend/.env.example', 'EXAMPLE=')
        archive.writestr('NaiviSense-final/backend/app/main.py', 'pass')
    assert release.check_archive(path, source=True) == 2
    with pytest.raises(ValueError, match='APK'):
        release.check_archive(path)
