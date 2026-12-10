"""패치스텝(Patchstep) 패치 매니페스트·월드 상태 API 서버."""

from contextlib import closing, suppress
from datetime import datetime, timezone
import hashlib, hmac, json, logging, os, queue, sys, threading, time
from typing import Literal, Optional

from fastapi import Depends, FastAPI, Header, HTTPException, Request, Response
from fastapi.responses import JSONResponse
from prometheus_client import CONTENT_TYPE_LATEST, Counter, Gauge, Histogram, generate_latest
from pydantic import BaseModel, Field
import pymysql
import redis
from redis.backoff import NoBackoff
from redis.retry import Retry

# 단일 줄 텍스트 로그(요청 본문·헤더·비밀 값 출력 금지)
logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s", stream=sys.stdout)
logger = logging.getLogger("patchstep")

_env_bool = lambda k, d="false": os.getenv(k, d).strip().lower() in ("1", "true", "yes")
DB_HOST, DB_PORT = os.getenv("DB_HOST", "mariadb"), int(os.getenv("DB_PORT", "3306"))
DB_NAME, DB_USER = os.getenv("DB_NAME", "patchstep"), os.getenv("DB_USER", "patchstep_app")
DB_PASSWORD, SIGNING_KEY, DEPLOY_TOKEN = os.getenv("DB_PASSWORD", ""), os.getenv("SIGNING_KEY", ""), os.getenv("DEPLOY_TOKEN", "")
VALKEY_HOST, VALKEY_PORT = os.getenv("VALKEY_HOST", "valkey"), int(os.getenv("VALKEY_PORT", "6379"))
CACHE_TTL_SECONDS, VALKEY_TIMEOUT_S = int(os.getenv("CACHE_TTL_SECONDS", "30")), int(os.getenv("VALKEY_TIMEOUT_MS", "500")) / 1000.0
VALKEY_BYPASS, FAULT_INJECTION_ENABLED = _env_bool("VALKEY_BYPASS"), _env_bool("FAULT_INJECTION_ENABLED")

_missing = [k for k, v in (("DB_PASSWORD", DB_PASSWORD), ("SIGNING_KEY", SIGNING_KEY), ("DEPLOY_TOKEN", DEPLOY_TOKEN)) if not v]
if _missing:
    sys.stderr.write(f"필수 환경 변수 누락: {', '.join(_missing)}\n")
    sys.exit(1)

# Prometheus 지표(route 라벨은 라우트 템플릿으로 카디널리티 고정)
HTTP_REQUESTS = Counter("patchstep_http_requests_total", "HTTP 요청 수", ["method", "route", "status"])
HTTP_DURATION = Histogram("patchstep_http_request_duration_seconds", "HTTP 요청 지연(초)", ["route"], buckets=(0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1.0, 2.5))
CACHE_REQUESTS = Counter("patchstep_cache_requests_total", "Valkey 캐시 조회 결과", ["key", "result"])
DB_ERRORS = Counter("patchstep_db_errors_total", "MariaDB 오류 수")
FAULT_ACTIVE = Gauge("patchstep_fault_active", "장애 주입 활성 여부")

# 큐 기반 PyMySQL 연결 풀(크기 5), Valkey 클라이언트, 장애 주입 상태
_db_pool: queue.Queue = queue.Queue(maxsize=5)
# redis-py 기본 재시도(지수 백오프)를 끄고 타임아웃 즉시 DB로 폴백한다(가용성 우선)
valkey_client = redis.Redis(host=VALKEY_HOST, port=VALKEY_PORT, decode_responses=True, socket_timeout=VALKEY_TIMEOUT_S, socket_connect_timeout=VALKEY_TIMEOUT_S, retry=Retry(NoBackoff(), 0), retry_on_timeout=False)
_fault_lock, _fault_state = threading.Lock(), {"local": None, "global": None, "checked": 0.0}
# 짧은 회로 차단기: 실패 직후 DB 2초·Valkey 5초 동안 재시도하지 않아 장애 중 응답 지연을 막는다(앞단 stale 폴백이 즉시 동작)
_breaker = {"db": 0.0, "valkey": 0.0}
_BREAK_S = {"db": 2.0, "valkey": 5.0}

class DBUnavailable(Exception):
    pass

def _is_open(name: str) -> bool:
    return time.time() < _breaker[name]

def _trip(name: str) -> None:
    _breaker[name] = time.time() + _BREAK_S[name]

def _valkey(fn, *args):
    """Valkey 호출 래퍼: 차단 중이면 None, 실패하면 차단기를 열고 예외를 다시 던진다."""
    if _is_open("valkey"):
        raise ConnectionError("valkey breaker open")
    try:
        return getattr(valkey_client, fn)(*args)
    except Exception:
        _trip("valkey")
        raise

def _new_db_conn(connect_timeout: int = 2, rw_timeout: int = 3):
    return pymysql.connect(host=DB_HOST, port=DB_PORT, user=DB_USER, password=DB_PASSWORD, database=DB_NAME, charset="utf8mb4", cursorclass=pymysql.cursors.DictCursor, autocommit=True, connect_timeout=connect_timeout, read_timeout=rw_timeout, write_timeout=rw_timeout)

def _close_quietly(conn) -> None:
    if conn:
        with suppress(Exception):
            conn.close()

def _db_execute(sql: str, params: tuple = (), fetch: bool = True):
    if _is_open("db"):
        DB_ERRORS.inc()
        raise DBUnavailable()
    conn = None
    try:
        try:
            conn = _db_pool.get_nowait()
            # 재연결은 아래 _new_db_conn 한 번만 시도한다(ping 재연결까지 하면 장애 시 연결 대기가 두 배가 된다)
            conn.ping(reconnect=False)
        except Exception:
            _close_quietly(conn)
            conn = _new_db_conn()
        with conn.cursor() as cur:
            cur.execute(sql, params)
            res = cur.fetchall() if fetch else cur.rowcount
        try:
            _db_pool.put_nowait(conn)
        except queue.Full:
            conn.close()
        return res
    except Exception as exc:
        DB_ERRORS.inc()
        _close_quietly(conn)
        _trip("db")
        raise DBUnavailable() from exc

def _get_active_fault() -> Optional[dict]:
    now = time.time()
    with _fault_lock:
        if _fault_state["local"] and now >= _fault_state["local"]["expires_at"]:
            _fault_state["local"] = None
        if now - _fault_state["checked"] >= 1.0:
            _fault_state["checked"] = now
            with suppress(Exception):
                raw = _valkey("get", "fault:global")
                _fault_state["global"] = json.loads(raw) if raw else None
        if _fault_state["global"] and now >= _fault_state["global"].get("expires_at", 0):
            _fault_state["global"] = None
        active = _fault_state["local"] or _fault_state["global"]
    FAULT_ACTIVE.set(1 if active else 0)
    return active

def _apply_api_fault() -> Optional[JSONResponse]:
    fault = _get_active_fault()
    if fault and fault["mode"] == "error":
        return JSONResponse({"error": "fault_injected"}, status_code=503)
    if fault and fault["mode"] == "latency" and fault.get("latency_ms", 0) > 0:
        time.sleep(fault["latency_ms"] / 1000.0)
    return None

def _cache_get(key: str) -> Optional[dict]:
    if VALKEY_BYPASS:
        CACHE_REQUESTS.labels(key=key, result="bypass").inc()
        return None
    try:
        raw = _valkey("get", key)
        if raw is not None:
            CACHE_REQUESTS.labels(key=key, result="hit").inc()
            return json.loads(raw)
        CACHE_REQUESTS.labels(key=key, result="miss").inc()
    except Exception:
        CACHE_REQUESTS.labels(key=key, result="error").inc()
    return None

def _cache_set(key: str, payload: dict) -> None:
    if not VALKEY_BYPASS:
        with suppress(Exception):
            _valkey("setex", key, CACHE_TTL_SECONDS, json.dumps(payload))

class ManifestCreate(BaseModel):
    patch_version: str = Field(pattern=r"^[0-9]+\.[0-9]+\.[0-9]+$", max_length=32)
    file_name: str = Field(pattern=r"^[A-Za-z0-9._-]{1,128}$")
    sha256_hash: str = Field(pattern=r"^[0-9a-f]{64}$")

class FaultRequest(BaseModel):
    mode: Literal["error", "latency", "unready", "off"]
    duration_s: int = Field(default=60, ge=1, le=600)
    scope: Literal["local", "all"] = "local"
    latency_ms: int = Field(default=0, ge=0, le=5000)

def _verify_token(x_deploy_token: Optional[str] = Header(default=None, alias="X-Deploy-Token")) -> None:
    if not x_deploy_token or not hmac.compare_digest(x_deploy_token, DEPLOY_TOKEN):
        raise HTTPException(status_code=401, detail="unauthorized")

app = FastAPI(title="Patchstep API", docs_url=None, redoc_url=None, openapi_url=None)

@app.exception_handler(DBUnavailable)
def _db_unavailable_handler(request: Request, exc: DBUnavailable):
    return JSONResponse({"error": "db_unavailable"}, status_code=503)

@app.middleware("http")
async def _metrics_middleware(request: Request, call_next):
    start = time.perf_counter()
    try:
        response = await call_next(request)
    except Exception:
        response = JSONResponse({"error": "internal"}, status_code=500)
    elapsed = time.perf_counter() - start
    route_obj = request.scope.get("route")
    route = route_obj.path if route_obj and hasattr(route_obj, "path") else "unmatched"
    HTTP_REQUESTS.labels(method=request.method, route=route, status=str(response.status_code)).inc()
    HTTP_DURATION.labels(route=route).observe(elapsed)
    logger.info("%s %s %d %.1fms", request.method, route, response.status_code, elapsed * 1000.0)
    return response

@app.get("/api/v1/manifest")
def get_manifest():
    if err := _apply_api_fault():
        return err
    if cached := _cache_get("manifest:latest"):
        return {**cached, "cache_source": "valkey"}
    rows = _db_execute("SELECT id, patch_version, file_name, sha256_hash FROM manifests ORDER BY id ASC")
    files = [{"patch_version": r["patch_version"], "file_name": r["file_name"], "sha256": r["sha256_hash"]} for r in rows]
    canonical = json.dumps(files, sort_keys=True, separators=(",", ":")).encode("utf-8")
    sig = hmac.new(SIGNING_KEY.encode("utf-8"), canonical, hashlib.sha256).hexdigest()
    payload = {"latest_version": rows[-1]["patch_version"] if rows else "", "files": files, "signature": sig}
    _cache_set("manifest:latest", payload)
    return {**payload, "cache_source": "db"}

@app.get("/api/v1/worlds")
def get_worlds():
    if err := _apply_api_fault():
        return err
    if cached := _cache_get("worlds:all"):
        return {**cached, "cache_source": "valkey"}
    rows = _db_execute("SELECT id, name, status, updated_at FROM worlds ORDER BY id ASC")
    worlds = [{"id": r["id"], "name": r["name"], "status": r["status"], "updated_at": r["updated_at"].isoformat() if hasattr(r["updated_at"], "isoformat") else str(r["updated_at"])} for r in rows]
    payload = {"worlds": worlds}
    _cache_set("worlds:all", payload)
    return {**payload, "cache_source": "db"}

@app.post("/api/v1/manifest", status_code=201, dependencies=[Depends(_verify_token)])
def create_manifest(body: ManifestCreate):
    if err := _apply_api_fault():
        return err
    _db_execute("INSERT INTO manifests (patch_version, file_name, sha256_hash) VALUES (%s, %s, %s)", (body.patch_version, body.file_name, body.sha256_hash), fetch=False)
    with suppress(Exception):
        _valkey("delete", "manifest:latest")
    return {"status": "created", "patch_version": body.patch_version, "file_name": body.file_name}

@app.get("/healthz")
def healthz():
    db_state = "down"
    if not _is_open("db"):
        try:
            with closing(_new_db_conn(connect_timeout=1, rw_timeout=1)) as conn, conn.cursor() as cur:
                cur.execute("SELECT 1")
                db_state = "ok"
        except Exception:
            _trip("db")
    valkey_state = "bypass" if VALKEY_BYPASS else "down"
    if not VALKEY_BYPASS:
        with suppress(Exception):
            valkey_state = "ok" if _valkey("ping") else "down"
    fault = _get_active_fault()
    unready = bool(fault and fault["mode"] == "unready")
    return JSONResponse({"status": "unready" if unready else "ok", "db": db_state, "valkey": valkey_state}, status_code=503 if unready else 200)

@app.get("/metrics")
def metrics():
    _get_active_fault()
    return Response(content=generate_latest(), media_type=CONTENT_TYPE_LATEST)

@app.post("/fault_injection")
def fault_injection(body: FaultRequest):
    if not FAULT_INJECTION_ENABLED:
        return JSONResponse({"error": "not_found"}, status_code=404)
    expires_ts = None if body.mode == "off" else time.time() + body.duration_s
    record = None if body.mode == "off" else {"mode": body.mode, "latency_ms": body.latency_ms, "expires_at": expires_ts}
    if body.scope == "local":
        with _fault_lock:
            _fault_state["local"] = record
    else:
        try:
            if record is None:
                _valkey("delete", "fault:global")
            else:
                _valkey("setex", "fault:global", body.duration_s, json.dumps(record))
        except Exception:
            # 전체 파드 장애 창은 Valkey 키로만 공유되므로, 쓰기에 실패하면 적용된 것처럼 응답하지 않는다
            return JSONResponse({"error": "valkey_unavailable", "scope": "all"}, status_code=503)
        with _fault_lock:
            _fault_state["global"], _fault_state["checked"] = record, time.time()
    _get_active_fault()
    return {"mode": body.mode, "scope": body.scope, "expires_at": datetime.fromtimestamp(expires_ts, tz=timezone.utc).isoformat() if expires_ts else None}
