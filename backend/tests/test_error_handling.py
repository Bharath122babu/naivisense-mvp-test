from __future__ import annotations

import httpx
import sqlite3
import pytest
from sqlalchemy.exc import OperationalError, TimeoutError
from fastapi.testclient import TestClient
from app.main import app
from app.errors import AppError
from pydantic import BaseModel
from fastapi.exceptions import RequestValidationError
from sqlalchemy.orm.exc import StaleDataError


class ValidationProbe(BaseModel):
    password: int


@pytest.mark.parametrize('method,path,status,code', [
    ('get','/api/v1/does-not-exist',404,'NOT_FOUND'),
    ('delete','/health',405,'METHOD_NOT_ALLOWED'),
])
def test_framework_errors_use_envelope(client,method,path,status,code):
    response=getattr(client,method)(path)
    assert response.status_code==status
    assert response.json()['error']['code']==code
    assert response.headers['x-request-id']
    assert response.headers['cache-control']=='no-store'
    if status==405: assert 'GET' in response.headers['allow']


def test_validation_does_not_echo_password(client):
    secret='never-echo-this-secret'
    def validate(data:ValidationProbe): return {}
    before=list(app.router.routes)
    app.add_api_route('/api/v1/__validation_test',validate,methods=['POST'])
    try:
        response=client.post('/api/v1/__validation_test',json={'password':secret})
        assert response.status_code==422
        assert secret not in response.text
        assert all('input' not in item and 'ctx' not in item for item in response.json()['error']['details'])
    finally:
        app.router.routes[:]=before


@pytest.mark.parametrize('failure,status,code,retryable', [
    (OperationalError('SECRET SQL',{'password':'SECRET'},Exception('SECRET DATABASE')),503,'DATABASE_UNAVAILABLE',True),
    (TimeoutError('SECRET POOL'),503,'DATABASE_UNAVAILABLE',True),
    (OperationalError('SECRET SQL',{},sqlite3.OperationalError('no such column: SECRET')),500,'INTERNAL_ERROR',False),
    (httpx.ConnectError('SECRET URL'),502,'UPSTREAM_UNAVAILABLE',True),
    (httpx.ReadTimeout('SECRET URL'),504,'UPSTREAM_TIMEOUT',True),
    (RuntimeError('SECRET PASSWORD'),500,'INTERNAL_ERROR',False),
    (StaleDataError('SECRET SQL'),409,'EDIT_CONFLICT',False),
    (AppError(429,'RATE_LIMITED','Please wait',retryable=True),429,'RATE_LIMITED',True),
])
def test_error_boundaries_preserve_headers_and_hide_internals(client,caplog,failure,status,code,retryable):
    # Temporary test routes are removed even when an assertion fails.
    path='/api/v1/__error_boundary_test'
    def fail(): raise failure
    before=list(app.router.routes)
    app.add_api_route(path,fail,methods=['GET'])
    try:
        with TestClient(app,raise_server_exceptions=False) as probe:
            response=probe.get(path,headers={'X-Request-ID':'error-test-123'})
        error=response.json()['error']
        assert response.status_code==status
        assert error['code']==code
        assert error['retryable'] is retryable
        assert 'SECRET' not in response.text
        assert 'SECRET' not in caplog.text
        assert response.headers['x-request-id']=='error-test-123'
        assert response.headers['x-content-type-options']=='nosniff'
        assert response.headers['cache-control']=='no-store'
        if status in {429,503}: assert int(response.headers['retry-after'])>0
    finally:
        app.router.routes[:]=before


def test_custom_validator_messages_and_mapping_keys_never_echo_input(client):
    path='/api/v1/__validation_privacy_test'
    secret='private_submitted_value'
    def fail():
        raise RequestValidationError([{'type':'value_error','loc':('body','payload',secret),
            'msg':f'Invalid value: {secret}','input':secret,'ctx':{'error':ValueError(secret)},
            'url':f'https://example.invalid/{secret}'}])
    before=list(app.router.routes)
    app.add_api_route(path,fail,methods=['POST'])
    try:
        response=client.post(path,json={})
        assert response.status_code==422
        assert secret not in response.text
        assert response.json()['error']['details']==[
            {'type':'value_error','loc':['body','payload','field'],'msg':'Please check this field'}]
    finally:
        app.router.routes[:]=before
