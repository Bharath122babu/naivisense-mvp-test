"""Preview/resume additive legacy metadata work. Never invent historic consent.

Default is read-only. --apply changes only one bounded batch; the returned cursor
can be supplied to --after. Existing intake JSON, timestamps and clinical facts
are retained. Remote bytes are not fetched implicitly.
"""
import argparse
import hashlib
import json
from pathlib import Path
from app import models
from app.config import get_settings
from app.db import SessionLocal
from app.media_catalog import references
from app.services.center_time import aware


def run_batch(db,*,after='',batch_size=100,apply=False,derive_utc_birth_date=False,scan=False,scope='children'):
    if not 1<=batch_size<=500:raise ValueError('Batch size must be between 1 and 500')
    if scope not in {'children','accounts'}:raise ValueError('Unsupported backfill scope')
    cls=models.Child if scope=='children' else models.User
    rows=db.query(cls).filter(cls.id>after).order_by(cls.id).limit(batch_size).all()
    children=rows if scope=='children' else []
    report={'scope':scope,'examined':len(rows),'birth_dates_derived':0,'legacy_sections_unvalidated':0,'media_registered':0,
            'media_missing_local':0,'media_scan_required':0,'remote_requires_recovery_inventory':0,
            'applied':apply,'next_cursor':rows[-1].id if rows else None}
    urls={}
    for child in children:
        report['legacy_sections_unvalidated']+=not bool(child.intake_schema_versions)
        if child.birth_date is None and derive_utc_birth_date:
            report['birth_dates_derived']+=1
            if apply:child.birth_date=aware(child.dob).date()
        for relative in references({'photo':child.photo_url,'documents':child.documents}):urls[relative]=(child.center_id,child.id)
        for cls,field in ((models.Video,'url'),(models.HomeTaskLog,'evidence_url')):
            for row in db.query(cls).filter_by(child_id=child.id):
                for relative in references(getattr(row,field)):urls[relative]=(child.center_id,child.id)
    if scope=='accounts':
        for user in rows:
            center=user.id if user.role=='center_head' else user.center_id
            data={'photo':user.photo_url}
            if user.role=='center_head':
                profile=db.get(models.CenterProfile,user.id)
                if profile:data['registration']=profile.registration_doc_url
            else:
                profile=db.get(models.TherapistProfile,user.id)
                if profile:data.update(degree=profile.degree_certificate_url,identity=profile.identity_proof_url)
            for relative in references(data):urls[relative]=(center,None)
    root=Path(get_settings().upload_dir).resolve()
    for relative,(center,child_id) in urls.items():
        url='/api/v1/media/'+relative
        if db.query(models.MediaAsset.id).filter_by(url=url).first():continue
        if get_settings().media_storage_backend!='local':
            # A playback cache is not authoritative. Inventory the remote store
            # through managed recovery; do not fabricate checksums from cache.
            report['remote_requires_recovery_inventory']+=1;continue
        path=(root/relative).resolve()
        if root not in path.parents or not path.is_file():report['media_missing_local']+=1;continue
        state='not_scanned'
        if scan:
            from app.services.media_scan import scan as scan_file
            state=scan_file(path)
        if state!='clean':report['media_scan_required']+=1
        report['media_registered']+=1
        if apply:
            import mimetypes
            with path.open('rb') as content:checksum=hashlib.file_digest(content,'sha256').hexdigest()
            db.add(models.MediaAsset(url=url,storage_backend=get_settings().media_storage_backend,
                content_type=mimetypes.guess_type(path.name)[0] or 'application/octet-stream',size_bytes=path.stat().st_size,
                sha256=checksum,center_id=center,child_id=child_id,state='linked',scan_state=state))
    if apply:
        db.add(models.AuditEvent(action='foundation.backfill',details={k:v for k,v in report.items() if k!='next_cursor'}))
        db.commit()
    return report


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--after',default='');parser.add_argument('--batch-size',type=int,default=100)
    parser.add_argument('--scope',choices=['children','accounts'],default='children')
    parser.add_argument('--apply',action='store_true');parser.add_argument('--derive-utc-birth-date',action='store_true')
    parser.add_argument('--scan',action='store_true')
    args=parser.parse_args()
    with SessionLocal() as db:
        print(json.dumps(run_batch(db,after=args.after,batch_size=args.batch_size,apply=args.apply,
            derive_utc_birth_date=args.derive_utc_birth_date,scan=args.scan,scope=args.scope)))


if __name__=='__main__':main()
