"""Seed demo accounts for all NaiviSense roles."""
import os
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BACKEND = ROOT / 'backend'
sys.path.insert(0, str(BACKEND))

os.environ['ENVIRONMENT'] = 'development'
os.environ['DATABASE_URL'] = f'sqlite:///{ROOT / "backend" / "naivisense.db"}'
os.environ['FIELD_ENCRYPTION_KEY'] = 'dev-field-encryption-key-32-bytes-long!'
os.environ['JWT_ACCESS_SECRET'] = 'dev-jwt-access-secret-32-bytes-long-naivisense'
os.environ['JWT_REFRESH_SECRET'] = 'dev-jwt-refresh-secret-32-bytes-long-naivisense'

from app.db import SessionLocal
from app.models import User, CenterProfile, ParentProfile, TherapistProfile
from app.security import hash_password

def seed():
    with SessionLocal() as db:
        # Platform Admin (existing)
        pa = db.query(User).filter(User.phone == '+919000000001').first()
        if not pa:
            pa = User(
                name='Local Platform Admin',
                phone='+919000000001',
                email='admin@example.com',
                password_hash=hash_password('12345678abcd'),
                role='platform_admin',
                is_verified=True
            )
            db.add(pa)
            db.flush()

        # 1. Centre Head
        ch = db.query(User).filter(User.phone == '+919000000002').first()
        if not ch:
            ch = User(
                name='Dr. Rajesh Sharma',
                phone='+919000000002',
                email='centerhead@naivisense.com',
                password_hash=hash_password('12345678abcd'),
                role='center_head',
                is_verified=True
            )
            db.add(ch)
            db.flush()
            cp = CenterProfile(
                user_id=ch.id,
                center_name='Aura Pediatric Care Centre',
                status='active',
                centre_code='AUR01'
            )
            db.add(cp)
            print('Seeded Center Head: +919000000002')

        center_id = ch.id

        # 2. Therapist
        th = db.query(User).filter(User.phone == '+919000000003').first()
        if not th:
            th = User(
                name='Priya Patel',
                phone='+919000000003',
                email='therapist@naivisense.com',
                password_hash=hash_password('12345678abcd'),
                role='therapist',
                is_verified=True,
                center_id=center_id
            )
            db.add(th)
            db.flush()
            tp = TherapistProfile(user_id=th.id, center_id=center_id, qualification='Occupational Therapy Specialist')
            db.add(tp)
            print('Seeded Therapist: +919000000003')

        # 3. Lead Therapist
        lt = db.query(User).filter(User.phone == '+919000000004').first()
        if not lt:
            lt = User(
                name='Ananya Sen',
                phone='+919000000004',
                email='lead@naivisense.com',
                password_hash=hash_password('12345678abcd'),
                role='lead_therapist',
                is_verified=True,
                center_id=center_id
            )
            db.add(lt)
            print('Seeded Lead Therapist: +919000000004')

        # 4. Parent
        p = db.query(User).filter(User.phone == '+919000000005').first()
        if not p:
            p = User(
                name='Vikram Mehta',
                phone='+919000000005',
                email='parent@naivisense.com',
                password_hash=hash_password('12345678abcd'),
                role='parent',
                is_verified=True,
                center_id=center_id
            )
            db.add(p)
            db.flush()
            pp = ParentProfile(user_id=p.id, center_id=center_id)
            db.add(pp)
            print('Seeded Parent: +919000000005')

        # 5. Dietician
        dt = db.query(User).filter(User.phone == '+919000000006').first()
        if not dt:
            dt = User(
                name='Sneha Rao',
                phone='+919000000006',
                email='dietician@naivisense.com',
                password_hash=hash_password('12345678abcd'),
                role='dietician',
                is_verified=True,
                center_id=center_id
            )
            db.add(dt)
            print('Seeded Dietician: +919000000006')

        # 6. Clinical Psychologist
        cp_user = db.query(User).filter(User.phone == '+919000000007').first()
        if not cp_user:
            cp_user = User(
                name='Dr. Arun Kumar',
                phone='+919000000007',
                email='psychologist@naivisense.com',
                password_hash=hash_password('12345678abcd'),
                role='clinical_psychologist',
                is_verified=True,
                center_id=center_id
            )
            db.add(cp_user)
            print('Seeded Clinical Psychologist: +919000000007')

        db.commit()
        print('All 7 roles are available in local database!')

if __name__ == '__main__':
    seed()
