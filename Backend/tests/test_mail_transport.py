"""Credentials must only be sent after a verified SMTP TLS handshake."""
from dataclasses import replace
import ssl
import pytest
from app.config import get_settings
from app.services import mail


@pytest.mark.parametrize('implicit_tls', [False, True])
def test_recovery_transport_verifies_certificate_before_login(monkeypatch, implicit_tls):
    settings = replace(get_settings(), recovery_smtp_host='smtp.example.test',
                       recovery_smtp_port=465 if implicit_tls else 587,
                       recovery_smtp_user='sender', recovery_smtp_password='private-placeholder',
                       recovery_smtp_from='care@example.test', recovery_smtp_ssl=implicit_tls)
    monkeypatch.setattr(mail, 'get_settings', lambda: settings)
    calls = []
    class SMTP:
        def __init__(self, host, port, *, timeout, context=None):
            assert timeout == 10
            self.context = context
        def __enter__(self): return self
        def __exit__(self, *_): pass
        def starttls(self, *, context):
            self.context = context
        def login(self, *_):
            assert self.context.verify_mode == ssl.CERT_REQUIRED
            assert self.context.check_hostname is True
            calls.append('verified-login')
        def send_message(self, message):
            calls.append('sent')
    monkeypatch.setattr(mail.smtplib, 'SMTP_SSL' if implicit_tls else 'SMTP', SMTP)
    assert mail.send_account_email('recipient@example.test', 'Recovery', 'Private link') is True
    assert calls == ['verified-login', 'sent']


def test_failed_tls_handshake_never_sends_password_or_email(monkeypatch):
    settings = replace(get_settings(), recovery_smtp_host='smtp.example.test', recovery_smtp_port=587,
                       recovery_smtp_user='sender', recovery_smtp_password='private-placeholder',
                       recovery_smtp_from='care@example.test', recovery_smtp_ssl=False)
    monkeypatch.setattr(mail, 'get_settings', lambda: settings)
    class SMTP:
        def __init__(self, *_, **__): pass
        def __enter__(self): return self
        def __exit__(self, *_): pass
        def starttls(self, **_): raise ssl.SSLCertVerificationError('untrusted certificate')
        def login(self, *_): raise AssertionError('Password sent before verified TLS')
        def send_message(self, *_): raise AssertionError('Unverified email delivery')
    monkeypatch.setattr(mail.smtplib, 'SMTP', SMTP)
    assert mail.send_account_email('recipient@example.test', 'Recovery', 'Private link') is False
