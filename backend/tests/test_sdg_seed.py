"""Exercise the supplied synthetic dataset against a separate empty database."""
import json
from datetime import datetime,timezone
from pathlib import Path
import pytest
from sqlalchemy import create_engine
from sqlalchemy.orm import Session
from app.db import Base
from app import models
from app.services.sdg_seed import import_sdg,validate_seed,stable_id
from app.routers.assessments import compute
from app.services.ai_context import chat_child_context
from app.services.synthetic_workflows import fill_synthetic_workflows, workflow_counts


def test_supplied_synthetic_seed_preserves_assessments_and_builds_scoped_graphs(tmp_path,monkeypatch):
    # The fixture represents this historical instant. Its finite plans should
    # not start failing the projection assertion as the wall clock advances.
    from app.services import ai_context
    as_of=datetime(2026,10,8,4,tzinfo=timezone.utc)
    class FixtureClock(datetime):
        @classmethod
        def now(cls,tz=None):
            return as_of.astimezone(tz) if tz else as_of.replace(tzinfo=None)
    monkeypatch.setattr(ai_context,'datetime',FixtureClock)
    data=json.loads((Path(__file__).parents[1]/'fixtures/naivisense_seed.json').read_text())
    engine=create_engine('sqlite:///'+(tmp_path/'seed.db').as_posix())
    Base.metadata.create_all(engine)
    try:
        with Session(engine) as db:
            report=import_sdg(db,data,as_of=as_of)
            db.commit()
            assert report['counts']['children']==10 and report['counts']['users']==17
            assert report['counts']['assessments']==30 and report['counts']['diet_plans']==6
            assert report['counts']['session_feedback']==80
            assert report['counts']['reviews']==30
            assert report['counts']['diet_requests']==10
            from app.services.sdg_quality import verify_sdg_quality
            from app.services.sdg_refinement import refine_sdg
            centre=db.query(models.User).filter_by(role='center_head').one().id
            assert verify_sdg_quality(db,centre,as_of=as_of)['passed']
            manifest=db.query(models.SystemSetting).filter_by(center_id=centre,key='sdg_manifest').one()
            original_manifest=manifest.value
            manifest.value={**manifest.value,'model_shape_sha256':'stale-schema'}
            db.flush()
            with pytest.raises(ValueError,match='current_schema_shape'):
                verify_sdg_quality(db,centre,as_of=as_of)
            manifest.value=original_manifest;db.flush()
            assert refine_sdg(db,centre,as_of=as_of)['already_refined']
            assert db.query(models.SessionNoteDraft).count()>0
            for plan in db.query(models.HomePlan).filter_by(is_active=True):
                assert len(plan.tasks)==3
                assert sum(t['duration_min'] for t in plan.tasks if t['frequency']=='daily')<=15
            for child in db.query(models.Child):
                assert child.birth_date is not None and child.intake_schema_versions['functional_baseline']==1
            for feedback in db.query(models.SessionFeedback):
                assert not feedback.comment.startswith('Synthetic demo:')
            assert {r.status for r in db.query(models.SessionChangeRequest)}=={'pending','accepted','declined'}
            for feedback in db.query(models.SessionFeedback):
                linked=db.get(models.Session,feedback.session_id)
                child=db.get(models.Child,feedback.child_id)
                assert linked.status=='completed' and 1<=feedback.rating<=5
                assert feedback.parent_id==child.parent_id and linked.child_id==child.id
                assert feedback.therapist_id==linked.therapist_id and linked.center_id==feedback.center_id
                assert feedback.created_at>=linked.end_at
            for child in db.query(models.Child):
                completed=db.query(models.Session).filter_by(child_id=child.id,status='completed').count()
                reviewed=db.query(models.SessionFeedback).filter_by(child_id=child.id).count()
                assert completed-reviewed>=2
            for review in db.query(models.Review):
                assert review.period_start<review.period_end<=review.created_at
            # Replaying enrichment preserves edits, manual follow-ups and base data.
            feedback=db.query(models.SessionFeedback).first()
            feedback.reply='Manual reply retained'
            follow=db.query(models.Session).filter_by(follow_up_status='open').first()
            follow.follow_up_resolution='Manual follow-up retained'
            db.commit()
            counts=workflow_counts(db,follow.center_id)
            protected=[(s.id,s.scheduled_at,s.end_at,s.status,s.notes) for s in db.query(models.Session).order_by(models.Session.id)]
            replay=fill_synthetic_workflows(db,follow.center_id,as_of=as_of)
            db.commit()
            assert not replay['created'] and replay['after']==counts
            assert feedback.reply=='Manual reply retained' and follow.follow_up_resolution=='Manual follow-up retained'
            assert protected==[(s.id,s.scheduled_at,s.end_at,s.status,s.notes) for s in db.query(models.Session).order_by(models.Session.id)]
            # Guard rejects a mixed real/synthetic cohort before adding anything.
            child=db.query(models.Child).first()
            original_consent=child.consent_record
            child.consent_record={'synthetic_data':False}
            db.flush()
            with pytest.raises(ValueError,match='marked synthetic'):
                fill_synthetic_workflows(db,follow.center_id,as_of=as_of)
            assert workflow_counts(db,follow.center_id)==counts
            child.consent_record=original_consent
            db.flush()
            from app.services import synthetic_workflows
            from types import SimpleNamespace
            monkeypatch.setattr(synthetic_workflows,'get_settings',lambda:SimpleNamespace(production_like=True))
            with pytest.raises(ValueError,match='production/staging'):
                fill_synthetic_workflows(db,follow.center_id,as_of=as_of)
            for family in data['families']:
                for source in family['children']:
                    child=db.get(models.Child,stable_id(source['ref']))
                    parent=db.get(models.User,child.parent_id)
                    assessments=db.query(models.Assessment).filter_by(child_id=child.id).order_by(models.Assessment.date).all()
                    for actual,original in zip(assessments,source['assessments']):
                        assert actual.domain_data==original['domain_data']
                        assert actual.domain_scores==compute(original['domain_data'])[0]
                    notes=[s.notes for s in db.query(models.Session).filter_by(child_id=child.id,status='completed')]
                    assert len(notes)>=2 and all(n['synthetic_generated'] for n in notes)
                    for n in notes:
                        assert all(n[key] is None or 0<=n[key]<=10 for key in ('attention_score','communication_score','motor_score','behavior_score'))
                    context=chat_child_context(db,parent,child)
                    assert context['care_records']['scope']=='parent'
                    assert 'assessments' not in context['care_records'] and 'sessions' not in context['care_records']
                    assert bool(context['care_records']['diet_plans'])==bool(source['diet_plan'])
                    assert len(context['care_records']['home_plans'])==1
            with pytest.raises(ValueError,match='empty database'):
                import_sdg(db,data)
            assert db.query(models.Child).count()==10
    finally:
        engine.dispose()


def test_invalid_synthetic_seed_rejected_before_writes():
    data=json.loads((Path(__file__).parents[1]/'fixtures/naivisense_seed.json').read_text())
    data['families'][0]['children'][0]['behaviour']['attendance_rate']=1.5
    with pytest.raises(ValueError,match='0..1'):validate_seed(data)
