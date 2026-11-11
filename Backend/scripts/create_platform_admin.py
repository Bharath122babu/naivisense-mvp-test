"""Owner-only interactive bootstrap. Never accepts a password on the command line."""
import argparse,getpass,sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from sqlalchemy import text
from app.db import SessionLocal
from app import models
from app.security import hash_password
from app.validation import ensure_phone,ensure_email
from app.config import get_settings

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--name',required=True)
    parser.add_argument('--phone',required=True)
    parser.add_argument('--email',required=True)
    args=parser.parse_args()
    name=args.name.strip()
    if not 2<=len(name)<=100:raise SystemExit('Name must be 2–100 characters')
    phone,email=ensure_phone(args.phone),ensure_email(args.email)
    if not email:raise SystemExit('An administrator email is required')
    with SessionLocal() as db:
        if db.bind.dialect.name=='postgresql' and not db.execute(text('SELECT rolsuper OR rolcreaterole FROM pg_roles WHERE rolname=current_user')).scalar_one():
            raise SystemExit('Use database owner credentials for platform-admin bootstrap')
        if db.query(models.User).filter((models.User.phone==phone)|(models.User.email==email)).first():raise SystemExit('Phone or email already belongs to an account')
        password=getpass.getpass('Platform administrator password: ')
        if password!=getpass.getpass('Confirm password: '):raise SystemExit('Passwords do not match')
        if len(password)<(12 if get_settings().production_like else 8):raise SystemExit('Password does not meet the configured minimum length')
        user=models.User(name=name,phone=phone,email=email,password_hash=hash_password(password),role='platform_admin',center_id=None,is_verified=True)
        db.add(user);db.flush()
        db.add(models.AuditEvent(actor_id=user.id,action='platform_admin.created',target_id=user.id,details={}))
        db.commit()
    print('Platform administrator created. Sign in through the normal login screen.')

if __name__=='__main__':main()
