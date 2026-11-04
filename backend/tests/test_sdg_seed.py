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
                        assert all(0<=n[key]<=10 for key in ('attention_score','communication_score','motor_score','behavior_score'))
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
