"""Bounds for legacy writes; extra display keys are ignored for compatibility."""
from typing import Annotated,Any,Literal
from pydantic import BaseModel,ConfigDict,Field,StrictStr,StrictInt,StrictBool,create_model
from sqlalchemy import String,Text,Integer,Boolean,Float,DateTime
from . import models
from .contracts import Identifier

class LegacyWrite(BaseModel):
    model_config=ConfigDict(extra='ignore')
    expected_edit_version: Annotated[StrictStr,Field(max_length=80)]|None=None

def contract(name,*classes,overrides=None):
    fields={}
    for cls in classes:
        for column in cls.__table__.columns:
            if column.name in {'id','created_at','updated_at','deleted_at','deleted_by','password_hash'} or column.name.endswith('_encrypted'):continue
            kind=column.type
            if isinstance(kind,String):annotation=Annotated[StrictStr,Field(max_length=kind.length or 5000)]
            elif isinstance(kind,Text):annotation=Annotated[StrictStr,Field(max_length=5000)]
            elif isinstance(kind,Integer):annotation=StrictInt
            elif isinstance(kind,Boolean):annotation=StrictBool
            elif isinstance(kind,Float):annotation=Annotated[float,Field(allow_inf_nan=False)]
            elif isinstance(kind,DateTime):annotation=Annotated[StrictStr,Field(max_length=80)]
            else:annotation=Any
            if column.nullable:annotation=annotation|None
            # An omitted required DB field is handled by the route's create
            # requirements. An explicit null is rejected for non-null fields.
            fields[column.name]=(annotation,None)
    fields.update(overrides or {})
    return create_model(name,__base__=LegacyWrite,**fields)

AlertWrite=contract('AlertWrite',models.Alert,overrides={'status':(Literal['open','seen','in_progress','resolved','dismissed'],None),'severity':(Literal['low','medium','high','critical'],None),'priority':(Literal['low','normal','high','urgent'],None),'childId':(str,None)})
ConcernWrite=contract('ConcernWrite',models.Concern,overrides={'status':(Literal['open','in_progress','resolved','dismissed'],None),'childId':(str,None)})
GoalWrite=contract('GoalWrite',models.Goal,overrides={'status':(Literal['proposed','accepted','active','paused','completed','archived'],None),'childId':(str,None),'expected_version':(StrictInt|None,None)})
ReviewWrite=contract('ReviewWrite',models.Review,overrides={'status':(Literal['draft','published','archived'],None),'childId':(str,None),'expected_version':(StrictInt|None,None)})
NotificationWrite=contract('NotificationWrite',models.Notification)
DietRequestWrite=contract('DietRequestWrite',models.DietRequest,overrides={'status':(Literal['requested','accepted','in_progress','completed','rejected','cancelled'],None),'childId':(str,None)})
AttendanceWrite=contract('AttendanceWrite',models.Attendance,overrides={'status':(Literal['present','absent','late'],None),'attendance_id':(Identifier,None),'attendance_ids':(Annotated[list[Identifier],Field(min_length=1,max_length=100)]|None,None),'id':(Identifier,None),'location':(dict,None)})
UserWrite=contract('UserWrite',models.User,models.TherapistProfile,overrides={'phone':(Annotated[StrictStr,Field(max_length=40)],None)})
ChildWrite=contract('ChildWrite',models.Child,overrides={'therapists':(list,None),'goals':(dict,None)})
TimingWrite=contract('TimingWrite',models.SessionTiming)
ChatThreadWrite=contract('ChatThreadWrite',models.ChatThread,overrides={'child_name':(Annotated[StrictStr,Field(max_length=120)]|None,None),'new_thread':(StrictBool|None,None)})
ChatMessageWrite=contract('ChatMessageWrite',overrides={'message':(Annotated[StrictStr,Field(min_length=1,max_length=10000)],None),'input_mode':(Literal['text','speech'],'text')})
KnowledgeWrite=contract('KnowledgeWrite',models.KnowledgeDocument,overrides={'content':(Annotated[StrictStr,Field(min_length=10,max_length=200000)],None),'category':(Annotated[StrictStr,Field(max_length=40)],None),'audience':(Literal['clinical','parent'],None)})
