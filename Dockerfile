# Disposable team testing only. Free cloud filesystems do not preserve uploads.
FROM python:3.13-slim
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1 PIP_NO_CACHE_DIR=1
RUN useradd --create-home --uid 1000 tester
WORKDIR /app/backend
COPY backend/requirements.lock ./requirements.lock
RUN pip install --no-cache-dir -r requirements.lock
COPY backend/app ./app
COPY backend/alembic ./alembic
COPY backend/alembic.ini ./
COPY backend/scripts ./scripts
COPY naivisense/build/web /app/frontend
RUN mkdir /app/team-test && chown -R tester:tester /app
ENV FRONTEND_DIST=/app/frontend TEAM_TEST_DATA_DIR=/app/team-test
USER tester
EXPOSE 10000
CMD ["python", "-m", "scripts.serve_team_test", "--host", "0.0.0.0"]
