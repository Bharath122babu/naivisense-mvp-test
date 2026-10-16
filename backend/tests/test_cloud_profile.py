"""Lost or stale cloud settings must never bootstrap a fresh local database."""
from pathlib import Path
import pytest
from scripts.cloud_profile import require_private_data_profile

GOOD='REQUIRE_POSTGRES=true\nDATABASE_URL=postgresql://private/provider\nMEDIA_STORAGE_BACKEND=vercel_blob\nBLOB_STORE_ID=store_private\nBLOB_READ_WRITE_TOKEN=private-test-placeholder\n'


def test_missing_private_cloud_settings_are_rejected_before_any_state_is_created(tmp_path):
    with pytest.raises(RuntimeError,match='configuration is missing'):
        require_private_data_profile(tmp_path/'missing.env')
    assert not list(tmp_path.iterdir())


@pytest.mark.parametrize('old,new',[
    ('postgresql://private/provider','sqlite:///old-backup.db'),
    ('REQUIRE_POSTGRES=true','REQUIRE_POSTGRES=false'),
    ('MEDIA_STORAGE_BACKEND=vercel_blob','MEDIA_STORAGE_BACKEND=local'),
    ('BLOB_READ_WRITE_TOKEN=private-test-placeholder','BLOB_READ_WRITE_TOKEN='),
])
def test_stale_cloud_profiles_do_not_silently_return_to_local_state(tmp_path,old,new):
    env=tmp_path/'private.env';env.write_text(GOOD.replace(old,new))
    with pytest.raises(RuntimeError):require_private_data_profile(env)


def test_configured_external_data_profile_can_start(tmp_path):
    env=tmp_path/'private.env';env.write_text(GOOD)
    require_private_data_profile(env)
