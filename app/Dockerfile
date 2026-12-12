# S5 패치: 구버전 python:3.11.4-slim-bullseye(CRITICAL 13, 'no fix' 포함) → Debian 13 trixie 기반으로 고정(다이제스트)
#   bookworm 후보는 CRITICAL 2건(affected·will_not_fix)이 남아 제외 — evidence/S5-sbom-patch.txt 0절
ARG BASE_IMAGE=python:3.11-slim-trixie@sha256:7032841967d07aa3353905945dc186901c89b6b319c61425f4439f677a4a8a34

# 1단계: 의존성 패키지 빌드
FROM ${BASE_IMAGE} AS builder
WORKDIR /build
COPY requirements.txt .
RUN pip install --no-cache-dir --prefix=/install -r requirements.txt

# 2단계: 최소 실행 이미지(비루트)
FROM ${BASE_IMAGE} AS runtime
ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1
WORKDIR /app

COPY --from=builder /install /usr/local
COPY main.py /app/main.py

USER 10001
EXPOSE 8000

HEALTHCHECK --interval=15s --timeout=3s --start-period=5s --retries=3 \
    CMD ["python", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/healthz', timeout=2)"]

CMD ["uvicorn", "main:app", "--host", "0.0.0.0", "--port", "8000", "--no-access-log"]
