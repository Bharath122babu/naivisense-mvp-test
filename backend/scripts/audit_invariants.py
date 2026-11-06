"""Read-only reconciliation counts; no patient content or automatic repair."""
import argparse
import json
from datetime import datetime,timezone
from sqlalchemy import func,or_
from app import models
from app.db import Base,SessionLocal


def audit(db):
    results={}
    for mapper in Base.registry.mappers:
        cls=mapper.class_
        if cls is models.Child or not hasattr(cls,'child_id') or not hasattr(cls,'center_id') or cls is models.ResourceRevision:continue
        query=db.query(cls).outerjoin(models.Child,cls.child_id==models.Child.id).filter(
            cls.child_id.is_not(None),or_(models.Child.id.is_(None),cls.center_id!=models.Child.center_id))
        results[cls.__tablename__+'.child_centre_mismatch']=query.count()
    results['assignments.clinician_centre_mismatch']=db.query(models.ChildTherapist).join(models.Child,
        models.Child.id==models.ChildTherapist.child_id).join(models.User,
        models.User.id==models.ChildTherapist.therapist_id).filter(or_(models.User.center_id!=models.Child.center_id,
        ~models.User.role.in_(['therapist','lead_therapist']))).count()
    for cls,plan_cls,field in ((models.HomeTaskLog,models.HomePlan,'home_plan_id'),(models.MealLog,models.DietPlan,'diet_plan_id')):
        results[cls.__tablename__+'.plan_mismatch']=db.query(cls).join(plan_cls,getattr(cls,field)==plan_cls.id).filter(
            or_(cls.child_id!=plan_cls.child_id,cls.center_id!=plan_cls.center_id)).count()
    for kind,cls in (('home',models.HomeTaskLog),('diet',models.MealLog),('attendance',models.Attendance)):
        results['verification.'+kind+'_target_mismatch']=db.query(models.Verification).outerjoin(cls,
            cls.id==models.Verification.log_id).filter(models.Verification.log_type==kind,or_(cls.id.is_(None),
            models.Verification.child_id!=cls.child_id,models.Verification.center_id!=cls.center_id)).count()
    exact=db.query(models.ChildTherapist.id).filter(models.ChildTherapist.child_id==models.Session.child_id,
        models.ChildTherapist.therapist_id==models.Session.therapist_id,
        models.ChildTherapist.therapy_type==models.Session.type).exists()
    results['scheduled_sessions.missing_exact_assignment']=db.query(models.Session).filter(
        models.Session.status=='scheduled',models.Session.end_at>=datetime.now(timezone.utc),~exact).count()
    return {'read_only':True,'checks':results,'violations':sum(results.values()),
            'scope':'Relational/active-booking consistency; not clinical interpretation or complete database authorization proof'}


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__);parser.parse_args()
    with SessionLocal() as db:report=audit(db)
    print(json.dumps(report,indent=2))
    raise SystemExit(1 if report['violations'] else 0)
