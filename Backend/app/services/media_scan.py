"""Bounded ClamD INSTREAM scan; unavailable/unknown never means clean."""
import socket
import struct
import time
from ..config import get_settings
from ..errors import AppError


def _connection(settings):
    if not settings.clamav_host:
        raise AppError(503,'SCANNER_NOT_CONFIGURED','Private upload scanning is not configured',retryable=True)
    return socket.create_connection((settings.clamav_host,settings.clamav_port),timeout=5)


def _reply(connection):
    value=bytearray()
    while len(value)<4096:
        part=connection.recv(1024)
        if not part:break
        value.extend(part)
        if b'\0' in part:break
    return bytes(value).rstrip(b'\0\r\n')


def scan(path):
    settings=get_settings()
    if not settings.production_like and not settings.clamav_host:return 'not_scanned'
    deadline=time.monotonic()+60
    try:
        with _connection(settings) as connection,path.open('rb') as content:
            connection.settimeout(5);connection.sendall(b'zINSTREAM\0')
            while chunk:=content.read(64*1024):
                if time.monotonic()>deadline:raise OSError('scan deadline')
                connection.sendall(struct.pack('!I',len(chunk))+chunk)
            connection.sendall(b'\0\0\0\0');reply=_reply(connection)
        if reply==b'stream: OK':return 'clean'
        if reply.endswith(b' FOUND'):
            raise AppError(415,'UNSAFE_MEDIA','This file failed the security scan and was not accepted')
        raise AppError(503,'SCANNER_UNAVAILABLE','The file could not be scanned; retry later',retryable=True)
    except OSError:
        raise AppError(503,'SCANNER_UNAVAILABLE','Private upload scanning is temporarily unavailable',retryable=True) from None


def check_ready(settings):
    if not settings.clamav_host:return 'disabled_unconfigured' if settings.production_like else 'disabled_development'
    try:
        with _connection(settings) as connection:
            connection.sendall(b'zVERSIONCOMMANDS\0');reply=_reply(connection)
            if b'INSTREAM' not in reply or b'ClamAV' not in reply:raise OSError('unsupported scanner')
    except OSError:
        raise AppError(503,'SCANNER_UNAVAILABLE','Private upload scanning is not ready',retryable=True) from None
    return 'ok'


def require_clean(category,key):
    if not get_settings().production_like:return
    from ..db import SessionLocal
    from .. import models
    with SessionLocal() as db:
        asset=db.query(models.MediaAsset).filter_by(url=f'/api/v1/media/{category}/{key}').first()
        if not asset or asset.state!='linked' or asset.scan_state!='clean':
            raise AppError(409,'MEDIA_NOT_SCANNED','This file requires security review before it can be downloaded')
