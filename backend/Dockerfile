# ============================================================
# BeenAround — Backend
# ============================================================

FROM python:3.12-slim AS builder

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1

WORKDIR /build

RUN python -m venv /opt/venv

ENV PATH="/opt/venv/bin:${PATH}"

COPY pyproject.toml ./
COPY app/ ./app/

RUN pip install .


# ============================================================
# Runtime
# ============================================================

FROM python:3.12-slim AS runtime

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PATH="/opt/venv/bin:${PATH}" \
    BEENAROUND_ENVIRONMENT=production \
    BEENAROUND_DATABASE_URL=sqlite:////data/beenaround.db

WORKDIR /app

RUN groupadd --gid 10001 beenaround \
    && useradd \
        --uid 10001 \
        --gid 10001 \
        --no-create-home \
        --shell /usr/sbin/nologin \
        beenaround \
    && mkdir -p /data \
    && chown beenaround:beenaround /data

COPY --from=builder /opt/venv /opt/venv

COPY alembic.ini ./
COPY migrations/ ./migrations/
COPY scripts/ ./scripts/

USER beenaround

EXPOSE 8000

CMD ["sh", "-c", "exec uvicorn app.main:app --host 0.0.0.0 --port 8000 --workers 1 --log-level \"${BEENAROUND_LOG_LEVEL:-info}\" --no-proxy-headers"]