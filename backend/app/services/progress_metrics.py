from datetime import date,datetime,timedelta,timezone
from .. import models
from .center_time import today,aware,center_zone

def occurrence_count(item,start,end):
    if end<start:return 0
    days=item.get('days_of_week') or []
    weekdays=['mon','tue','wed','thu','fri','sat','sun']
    selected={int(day) if isinstance(day,int) else weekdays.index(str(day).lower()[:3]) for day in days if isinstance(day,int) and 0<=day<=6 or str(day).lower()[:3] in weekdays}
    selected=selected or set(range(7))
    if item.get('frequency')=='weekly':
        first=start-timedelta(days=start.weekday());last=end-timedelta(days=end.weekday())
        if first==last:return int(any(start.weekday()<=day<=end.weekday() for day in selected))
        weeks=(last-first).days//7+1
        return weeks-int(not any(day>=start.weekday() for day in selected))-int(not any(day<=end.weekday() for day in selected))
    weeks,remainder=divmod((end-start).days+1,7)
    return weeks*len(selected)+sum((start.weekday()+offset)%7 in selected for offset in range(remainder))


def _plan_window(plan,previous,successor,current,zone):
    """A replacement takes over its local calendar day, never its backdate.

    Legacy plans have no measured retirement timestamp. The successor creation
    instant is the best available boundary; an inactive final plan uses its last
    recorded update. Actual historical logs are retained separately below.
    """
    start=aware(plan.start_date).astimezone(zone).date()
    end=min(current,aware(plan.end_date).astimezone(zone).date())
    if previous:start=max(start,aware(plan.created_at).astimezone(zone).date())
    retired=plan.retired_at
    if retired is None and not plan.is_active:
        retired=successor.created_at if successor else plan.updated_at
    if retired is not None:
        retirement_day=aware(retired).astimezone(zone).date()
        end=min(end,retirement_day-timedelta(days=1)) if retirement_day>date.min else date.min
    return start,end

def _plan_pct(db,child,kind):
    plan_cls,log_cls,plan_key,item_key,entries=(models.HomePlan,models.HomeTaskLog,'home_plan_id','task_id','tasks') if kind=='home' else (models.DietPlan,models.MealLog,'diet_plan_id','meal_id','meals')
    current=today(db,child.center_id);zone=center_zone(db,child.center_id);expected=completed=0
    # Metadata imports may give several plans one timestamp. Retired plans must
    # precede the active replacement instead of depending on random hex IDs.
    plans=db.query(plan_cls).filter_by(child_id=child.id).order_by(plan_cls.created_at,plan_cls.is_active,plan_cls.id).all()
    logs_by_item={}
    all_logs=db.query(log_cls).filter(log_cls.child_id==child.id,getattr(log_cls,plan_key).in_([p.id for p in plans])).all() if plans else []
    for log in all_logs:logs_by_item.setdefault((getattr(log,plan_key),getattr(log,item_key)),[]).append(log)
    decisions={row.log_id:row.status for row in db.query(models.Verification).filter(
        models.Verification.child_id==child.id,models.Verification.log_id.in_([log.id for log in all_logs]),models.Verification.log_type==kind)} if all_logs else {}
    for index,plan in enumerate(plans):
        start,end=_plan_window(plan,plans[index-1] if index else None,plans[index+1] if index+1<len(plans) else None,current,zone)
        natural_start=aware(plan.start_date).astimezone(zone).date()
        natural_end=min(current,aware(plan.end_date).astimezone(zone).date())
        for item in getattr(plan,entries) or []:
            if item.get('archived'):continue
            due=occurrence_count(item,start,end)
            logs=[log for log in logs_by_item.get((plan.id,str(item.get(item_key))),[]) if natural_start<=log.log_date<=natural_end]
            def key(day):return day.isocalendar()[:2] if item.get('frequency')=='weekly' else day
            def expected_occurrence(day):
                if item.get('frequency')!='weekly':return start<=day<=end
                monday=day-timedelta(days=day.weekday())
                sunday=monday+timedelta(days=min(6,(date.max-monday).days))
                return occurrence_count(item,max(start,monday),min(end,sunday))>0
            inside={key(log.log_date) for log in logs if expected_occurrence(log.log_date)}
            outside={key(log.log_date) for log in logs}-inside
            def is_completed(log):
                decision=decisions.get(log.id)
                return decision=='approved' if decision in {'approved','rejected'} else log.status in {'completed','approved'}
            approved={key(log.log_date) for log in logs if is_completed(log)}
            # A task already performed before replacement remains in history,
            # including on the transition day, but unfinished predecessor work
            # must not keep accruing after it was replaced.
            expected+=due+len(outside)
            completed+=min(due,len(approved&inside))+len(approved&outside)
    return round(min(100,100*completed/expected),1) if expected else 0

def metrics(db,child):
    now=datetime.now(timezone.utc)
    sessions=db.query(models.Session).filter(models.Session.child_id==child.id,models.Session.status!='cancelled',models.Session.end_at<=now).all()
    ids=[session.id for session in sessions]
    attended=db.query(models.Attendance.session_id).filter(models.Attendance.session_id.in_(ids),models.Attendance.status.in_({'present','late'})).distinct().count()
    return {'home_plan_pct':_plan_pct(db,child,'home'),'diet_plan_pct':_plan_pct(db,child,'diet'),'attendance_pct':round(min(100,100*attended/len(sessions)),1) if sessions else 0,'completed_sessions':sum(s.status=='completed' for s in sessions)}
