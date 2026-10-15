import importlib.util
import json
import hashlib
from pathlib import Path
import pytest

spec=importlib.util.spec_from_file_location('pack',Path(__file__).resolve().parents[2]/'tools'/'package_release.py')
pack=importlib.util.module_from_spec(spec);spec.loader.exec_module(pack)


def test_packaging_rejects_changed_source_or_modified_compiled_app(tmp_path):
    frontend=tmp_path/'naivisense';lib=frontend/'lib';lib.mkdir(parents=True)
    (lib/'main.dart').write_text('first source')
    for name in ('pubspec.yaml','pubspec.lock'):(frontend/name).write_text('synthetic')
    web=frontend/'build'/'web';web.mkdir(parents=True)
    (web/'main.dart.js').write_bytes(b'synthetic compiled app')
    receipt={'inputs':pack.input_fingerprint(tmp_path),'compiled':hashlib.sha256((web/'main.dart.js').read_bytes()).hexdigest()}
    (web/'.build-receipt.json').write_text(json.dumps(receipt))
    pack.verify_build(tmp_path)
    (lib/'main.dart').write_text('changed source')
    with pytest.raises(SystemExit,match='stale'):pack.verify_build(tmp_path)
    (lib/'main.dart').write_text('first source')
    (web/'main.dart.js').write_bytes(b'modified compiled app')
    with pytest.raises(SystemExit,match='stale'):pack.verify_build(tmp_path)
