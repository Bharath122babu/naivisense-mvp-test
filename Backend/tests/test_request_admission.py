import pytest
from app.errors import AppError
from app.services.admission import RequestAdmission


def test_read_saturation_preserves_write_slots_and_releases_on_failure():
    admission=RequestAdmission(1,1)
    with admission.enter('GET'):
        with pytest.raises(AppError) as error:
            with admission.enter('GET'):raise AssertionError('not admitted')
        assert error.value.status_code==503
        with pytest.raises(ValueError):
            with admission.enter('POST'):
                with pytest.raises(AppError):
                    with admission.enter('POST'):raise AssertionError('not admitted')
                raise ValueError('client disconnected')
        assert admission.reserved==0 and admission.active==1
    assert admission.active==0
    with admission.enter('GET'):pass


def test_admission_rejects_before_rate_store(client,monkeypatch):
    from app import main
    monkeypatch.setattr(main,'request_admission',RequestAdmission(1,0))
    def forbidden(*_):raise AssertionError('must not touch rate store or database')
    monkeypatch.setattr(main,'_consume_request',forbidden)
    with main.request_admission.enter('GET'):
        response=client.get('/api/v1/children')
        assert response.status_code==503
        assert response.json()['error']['code']=='SERVER_BUSY'
        assert response.headers['retry-after']=='5'
        assert response.headers['cache-control']=='no-store'
        assert response.headers['x-request-id']
