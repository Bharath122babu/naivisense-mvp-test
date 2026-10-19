from __future__ import annotations
import smtplib
import ssl
from email.message import EmailMessage
from sqlalchemy.orm import Session
from .. import models
from ..security import decrypt_secret
from ..config import get_settings

def send_center_email(db:Session,center_id:str,to_email:str,subject:str,body:str)->bool:
    from .provider_boundary import release_read
    # Public tenants cannot make the API connect to arbitrary SMTP hosts.
    if get_settings().production_like:
        release_read(db)
        return send_account_email(to_email,subject,body)
    p=db.get(models.CenterProfile,center_id)
    if not p or not p.smtp_host or not p.smtp_user or not p.smtp_password_encrypted or not to_email: return False
    msg=EmailMessage(); msg["From"]=p.smtp_user; msg["To"]=to_email; msg["Subject"]=subject; msg.set_content(body)
    release_read(db)
    try:
        password=decrypt_secret(p.smtp_password_encrypted)
        if p.smtp_secure:
            with smtplib.SMTP_SSL(p.smtp_host,p.smtp_port,timeout=10,context=ssl.create_default_context()) as s: s.login(p.smtp_user,password); s.send_message(msg)
        else:
            with smtplib.SMTP(p.smtp_host,p.smtp_port,timeout=10) as s: s.starttls(context=ssl.create_default_context()); s.login(p.smtp_user,password); s.send_message(msg)
        return True
    except Exception:
        return False

def send_recovery_email(to_email:str,link:str)->bool:
    return send_account_email(to_email,"Reset your NaiviSense password","Use this link to reset your password. It expires in 30 minutes and can be used once.\n\n"+link+"\n\nIf you did not request this, ignore this email.")

def send_account_email(to_email:str,subject:str,body:str)->bool:
    settings=get_settings()
    if not all((settings.recovery_smtp_host,settings.recovery_smtp_user,settings.recovery_smtp_password,settings.recovery_smtp_from)):
        return False
    msg=EmailMessage()
    msg["From"]=settings.recovery_smtp_from
    msg["To"]=to_email
    msg["Subject"]=subject
    msg.set_content(body)
    try:
        if settings.recovery_smtp_ssl:
            with smtplib.SMTP_SSL(settings.recovery_smtp_host,settings.recovery_smtp_port,timeout=10,context=ssl.create_default_context()) as s:
                s.login(settings.recovery_smtp_user,settings.recovery_smtp_password)
                s.send_message(msg)
        else:
            with smtplib.SMTP(settings.recovery_smtp_host,settings.recovery_smtp_port,timeout=10) as s:
                s.starttls(context=ssl.create_default_context())
                s.login(settings.recovery_smtp_user,settings.recovery_smtp_password)
                s.send_message(msg)
        return True
    except (OSError,smtplib.SMTPException):
        return False
