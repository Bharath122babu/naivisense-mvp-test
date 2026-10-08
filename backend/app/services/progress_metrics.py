from datetime import datetime,timedelta,timezone
from .. import models
from .center_time import today,aware,center_zone

def occurrence_count(item,start,end):
    days=item.get('days_of_week') or []
    weekdays=['mon','tue','wed','thu','fri','sat','sun']
    selected={int(day) if isinstance(day,int) else weekdays.index(str(day).lower()[:3]) for day in days if isinstance(day,int) and 0<=day<=6 or str(day).lower()[:3] in weekdays}
    weeks=set();count=0;current=start
    while current<=end:
        if not selected or current.weekday() in selected:
            if item.get('frequency')=='weekly':weeks.add(current.isocalendar()[:2])
            else:count+=1
        current+=timedelta(days=1)
    return len(weeks) if item.get('frequency')=='weekly' else count

def _plan_pct(db,child,kind):
    plan_cls,log_cls,plan_key,item_key,entries=(models.HomePlan,models.HomeTaskLog,'home_plan_id','task_id','tasks') if kind=='home' else (models.DietPlan,models.MealLog,'diet_plan_id','meal_id','meals')
    current=today(db,child.center_id);zone=center_zone(db,child.center_id);expected=completed=0
    for plan in db.query(plan_cls).filter_by(child_id=child.id):
        start=aware(plan.start_date).astimezone(zone).date();end=min(current,aware(plan.end_date).astimezone(zone).date())
        if end<start:continue
        for item in getattr(plan,entries) or []:
            if item.get('archived'):continue
            due=occurrence_count(item,start,end);expected+=due
            count=db.query(log_cls).filter(getattr(log_cls,plan_key)==plan.id,getattr(log_cls,item_key)==str(item.get(item_key)),log_cls.log_date>=start,log_cls.log_date<=end,log_cls.status.in_({'completed','approved'})).count()
            completed+=min(due,count)
    return round(min(100,100*completed/expected),1) if expected else 0

def metrics(db,child):
    now=datetime.now(timezone.utc)
    sessions=db.query(models.Session).filter(models.Session.child_id==child.id,models.Session.status!='cancelled',models.Session.end_at<=now).all()
    ids=[session.id for session in sessions]
    attended=db.query(models.Attendance.session_id).filter(models.Attendance.session_id.in_(ids),models.Attendance.status.in_({'present','late'})).distinct().count()
    return {'home_plan_pct':_plan_pct(db,child,'home'),'diet_plan_pct':_plan_pct(db,child,'diet'),'attendance_pct':round(min(100,100*attended/len(sessions)),1) if sessions else 0,'completed_sessions':sum(s.status=='completed' for s in sessions)}
