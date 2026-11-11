"""Synthetic backup drill fixture; never part of application startup."""
import hashlib
import os
import sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from app import models
from app.db import SessionLocal
from app.security import encrypt_secret,decrypt_secret

if os.environ.get('NAIVISENSE_CI_OPERATIONS')!='true' or os.environ.get('PUBLIC_APP_URL')!='https://app.example.test':
    raise RuntimeError('This fixture is only for the explicitly configured CI environment')
uid='f'*24
payload=b'NaiviSense synthetic protected media fixture'
path=Path(os.environ['UPLOAD_DIR'])/'videos'/'ci-backup.bin'
with SessionLocal() as db:
    if sys.argv[1]=='seed':
        user=models.User(id=uid,center_id=uid,name='Synthetic backup center',phone='+919999999999',
            password_hash='unusable-ci-fixture',role='center_head',is_verified=True)
        db.add(user);db.flush()
        db.add(models.CenterProfile(user_id=uid,center_name='Synthetic backup center',
            google_refresh_token_encrypted=encrypt_secret('synthetic-encrypted-credential')))
        path.parent.mkdir(parents=True,exist_ok=True);path.write_bytes(payload)
        db.add(models.Video(center_id=uid,uploaded_by=uid,uploaded_by_role='center_head',
            title='Synthetic protected media',url='/api/v1/media/videos/ci-backup.bin',storage_key=str(path)))
        db.commit()
    else:
        assert db.get(models.User,uid).name=='Synthetic backup center'
        assert decrypt_secret(db.get(models.CenterProfile,uid).google_refresh_token_encrypted)=='synthetic-encrypted-credential'
        assert db.query(models.Video).filter_by(center_id=uid,storage_key=str(path)).count()==1
        assert hashlib.sha256(path.read_bytes()).digest()==hashlib.sha256(payload).digest()
print('Synthetic database, protected media and encryption-key recovery check passed')
