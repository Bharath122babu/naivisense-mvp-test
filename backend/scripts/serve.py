"""Start the API with private, bounded operational logs."""
import argparse
import uvicorn
from app.log_keeper import configure_logging, log_event


def main(argv=None):
    configure_logging()
    parser=argparse.ArgumentParser()
    parser.add_argument('--host',default='0.0.0.0')
    parser.add_argument('--port',type=int,default=8000)
    parser.add_argument('--migrate',action='store_true',help='Apply migrations before development Compose startup')
    args=parser.parse_args(argv)
    try:
        from app.config import get_settings
        settings=get_settings()
        if args.migrate:
            from alembic import command
            from alembic.config import Config
            migration=Config('alembic.ini')
            migration.attributes['keep_log_keeper']=True
            try:command.upgrade(migration,'head')
            except Exception as error:
                log_event('MIGRATION_FAILED',error=error,component='migration',dedupe=False)
                raise
        uvicorn.run('app.main:asgi_app',host=args.host,port=args.port,
                    workers=settings.api_workers,proxy_headers=True,
                    forwarded_allow_ips='*' if settings.production_like else '127.0.0.1',
                    timeout_keep_alive=5,access_log=False,log_config=None)
    except SystemExit as error:
        if error.code:
            log_event('SERVER_STARTUP_FAILED',error=error,stage='server_launch',dedupe=False)
        raise
    except Exception as error:
        log_event('SERVER_STARTUP_FAILED',error=error,stage='server_launch',dedupe=False)
        raise SystemExit(1) from None


if __name__=='__main__': main()
