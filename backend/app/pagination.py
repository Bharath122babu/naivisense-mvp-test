"""Bound list queries while keeping the existing JSON array contract."""
from fastapi import Query, Response
from sqlalchemy import inspect

class Page:
    def __init__(self, response: Response, offset: int = Query(0,ge=0), limit: int = Query(100,ge=1,le=200)):
        self.response=response; self.offset=offset; self.limit=limit

    def rows(self, query):
        # The primary key resolves ties in dates/names, keeping page order stable.
        model=query.column_descriptions[0]['entity']
        rows=query.order_by(*inspect(model).primary_key).offset(self.offset).limit(self.limit+1).all()
        self.response.headers['X-Page-Size']=str(self.limit)
        if len(rows)>self.limit:
            self.response.headers['X-Next-Offset']=str(self.offset+self.limit)
        return rows[:self.limit]
