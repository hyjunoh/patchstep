#!/usr/bin/env bash
# 앱 로컬 기능·장애 시험 (본인 PC Docker, 더미 데이터·더미 시크릿 전용 — 실제 환경·실제 비밀 값 사용 금지)
# 사용: bash tests/app-local-test.sh   (필요: docker, curl, python, GNU date)
# 스키마·시드는 DB VM과 같은 출처(terraform/modules/db-mariadb/templates/cloud-init.tftpl)에서 추출한다.
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"
NET=p2-test; IMG=patchstep-api:local-test; B=http://127.0.0.1:18000
DB_PW=local-dummy-pw-0001; SK=local-dummy-signing; TK=local-dummy-token
PY="$(command -v python || command -v python3)"
winpath() { if command -v cygpath >/dev/null 2>&1; then cygpath -m "$1"; else echo "$1"; fi; }
WORK="$(mktemp -d)"; FIX="$WORK/initdb"; mkdir -p "$FIX"
BODY="$WORK/body.json"; BODY_W="$(winpath "$BODY")"
sed -n '/^      CREATE DATABASE IF NOT EXISTS patchstep;/,/^      CREATE USER/p' \
  "$REPO/terraform/modules/db-mariadb/templates/cloud-init.tftpl" | sed '$d' | sed 's/^      //' > "$FIX/01-schema.sql"
grep -q 'CREATE TABLE IF NOT EXISTS patchstep.worlds' "$FIX/01-schema.sql" || { echo "스키마 추출 실패"; exit 1; }
printf "%s\n" "CREATE USER IF NOT EXISTS 'patchstep_app'@'%' IDENTIFIED BY '$DB_PW';" \
  "GRANT SELECT, INSERT, UPDATE, DELETE ON patchstep.* TO 'patchstep_app'@'%';" > "$FIX/02-user.sql"
chmod 755 "$FIX"; chmod 644 "$FIX"/*.sql
cleanup() { docker rm -f p2-api p2-api-bypass p2-db p2-valkey >/dev/null 2>&1; docker network rm "$NET" >/dev/null 2>&1; }
finish() { cleanup; rm -rf "$WORK"; }
trap finish EXIT
c() { rm -f "$BODY"; curl -s -o "$BODY" -w "%{http_code}" --max-time 15 "$@"; }
now() { date +%s%N; }
ms() { echo $(( ($(now) - $1) / 1000000 )); }
# 응답 JSON 필드 추출(식은 이 스크립트의 고정 문자열, 내장 함수는 len만 허용)
js() { "$PY" -c "import json,sys;d=json.load(open(sys.argv[1]));print(eval(sys.argv[2],{'__builtins__':{'len':len}},{'d':d}))" "$BODY_W" "$1" 2>/dev/null; }
body() { tr -d '\n' < "$BODY"; }
hdr() { echo; echo "## $1"; }
fault() { c -X POST -H 'Content-Type: application/json' -d "$1" "$B/fault_injection"; }
waitfor() { for _ in $(seq 1 60); do [ "$(c "$1")" = "200" ] && return 0; sleep 1; done; return 1; }

cleanup
hdr "0. 환경 (로컬 Docker, 더미 값)"
docker build -q -t "$IMG" "$REPO/app" >/dev/null && echo "build ok: $(docker image inspect -f '{{.Id}}' "$IMG" | cut -c1-19)"
docker network create "$NET" >/dev/null
MSYS_NO_PATHCONV=1 docker run -d --name p2-db --network "$NET" -e MARIADB_ROOT_PASSWORD=local-dummy-root-0001 \
  -v "$(winpath "$FIX"):/docker-entrypoint-initdb.d:ro" mariadb:11.4 >/dev/null
docker run -d --name p2-valkey --network "$NET" valkey/valkey:8.0-alpine valkey-server --save "" --appendonly no >/dev/null
for _ in $(seq 1 60); do docker exec p2-db mariadb -upatchstep_app -p"$DB_PW" -e 'SELECT 1' patchstep >/dev/null 2>&1 && break; sleep 1; done
VIP=$(docker inspect -f '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' p2-valkey)
DBIP=$(docker inspect -f '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' p2-db)
run_api() { # $1=name $2=host port $3...=extra env
  local n=$1 p=$2; shift 2
  MSYS_NO_PATHCONV=1 docker run -d --name "$n" --network "$NET" -p "127.0.0.1:$p:8000" --read-only --tmpfs /tmp --cap-drop ALL \
    -e DB_HOST="$DBIP" -e VALKEY_HOST="$VIP" -e DB_PASSWORD="$DB_PW" -e SIGNING_KEY="$SK" -e DEPLOY_TOKEN="$TK" "$@" "$IMG" >/dev/null
}
run_api p2-api 18000 -e FAULT_INJECTION_ENABLED=true
waitfor "$B/healthz" || { echo "API 기동 실패"; docker logs p2-api | tail -20; exit 1; }
echo "image: mariadb:11.4, valkey/valkey:8.0-alpine, api uid=$(docker exec p2-api id -u) (--read-only --cap-drop ALL)"
echo "DB_HOST·VALKEY_HOST=<컨테이너 IP> (K8s는 ClusterIP로 접속하므로, 중지 컨테이너의 Docker DNS 지연이 측정에 섞이지 않게 IP로 지정)"

hdr "F1. GET /api/v1/manifest Cache-Aside (db → valkey)"
r=$(c "$B/api/v1/manifest"); echo "1st $r source=$(js 'd["cache_source"]') latest=$(js 'd["latest_version"]') files=$(js 'len(d["files"])') sig_len=$(js 'len(d["signature"])')"
r=$(c "$B/api/v1/manifest"); echo "2nd $r source=$(js 'd["cache_source"]')"
hdr "F2. GET /api/v1/worlds Cache-Aside (db → valkey)"
r=$(c "$B/api/v1/worlds"); echo "1st $r source=$(js 'd["cache_source"]') worlds=$(js 'len(d["worlds"])')"
r=$(c "$B/api/v1/worlds"); echo "2nd $r source=$(js 'd["cache_source"]')"
hdr "F3. POST /api/v1/manifest 인증·검증·캐시 무효화"
NEW='{"patch_version":"9.9.9","file_name":"local-test-9.9.9.pak","sha256_hash":"'"$(printf 'x%.0s' $(seq 1 64) | tr x a)"'"}'
echo "토큰 없음: $(c -X POST -H 'Content-Type: application/json' -d "$NEW" "$B/api/v1/manifest")"
echo "잘못된 토큰: $(c -X POST -H 'Content-Type: application/json' -H 'X-Deploy-Token: wrong' -d "$NEW" "$B/api/v1/manifest")"
echo "형식 위반(sha256 길이): $(c -X POST -H 'Content-Type: application/json' -H "X-Deploy-Token: $TK" -d '{"patch_version":"9.9.9","file_name":"a.pak","sha256_hash":"abc"}' "$B/api/v1/manifest")"
echo "정상: $(c -X POST -H 'Content-Type: application/json' -H "X-Deploy-Token: $TK" -d "$NEW" "$B/api/v1/manifest") $(body)"
r=$(c "$B/api/v1/manifest"); echo "POST 직후 GET $r source=$(js 'd["cache_source"]') latest=$(js 'd["latest_version"]')"
hdr "F4. GET /healthz"
echo "$(c "$B/healthz") $(body)"
hdr "F5. GET /metrics 라벨(경로 템플릿, 원시 경로 미노출)"
c "$B/nope/12345" >/dev/null; c "$B/metrics" >/dev/null
grep -E '^patchstep_http_requests_total' "$BODY" | sed -E 's/ [0-9.e+]+$//' | sort
echo "원시 경로 라벨(/nope/12345) 건수: $(grep -c 'nope/12345' "$BODY")"
grep -E '^patchstep_(fault_active|cache_requests_total)' "$BODY" | head -8
hdr "F6. /fault_injection scope=local (error · latency · unready · off)"
echo "error 설정: $(fault '{"mode":"error","duration_s":30}')"; echo "  → manifest $(c "$B/api/v1/manifest") $(body)"
echo "off: $(fault '{"mode":"off"}')"; echo "  → manifest $(c "$B/api/v1/manifest")"
fault '{"mode":"latency","latency_ms":700,"duration_s":30}' >/dev/null; T=$(now); r=$(c "$B/api/v1/manifest"); echo "latency 700ms 설정 → manifest $r $(ms "$T")ms"
fault '{"mode":"unready","duration_s":30}' >/dev/null; echo "unready 설정 → healthz $(c "$B/healthz") $(body)"
fault '{"mode":"off"}' >/dev/null; echo "off → healthz $(c "$B/healthz")"
hdr "F7. /fault_injection scope=all (Valkey 키 fault:global 공유, 3초 후 만료)"
echo "error all 3s: $(fault '{"mode":"error","scope":"all","duration_s":3}') $(body)"
echo "  → manifest $(c "$B/api/v1/manifest") / fault:global TTL=$(docker exec p2-valkey valkey-cli TTL fault:global)"
sleep 4; echo "  4초 후 → manifest $(c "$B/api/v1/manifest") / fault:global EXISTS=$(docker exec p2-valkey valkey-cli EXISTS fault:global)"
hdr "F8. FAULT_INJECTION_ENABLED 미설정·VALKEY_BYPASS=true 인스턴스"
run_api p2-api-bypass 18001 -e VALKEY_BYPASS=true
waitfor "http://127.0.0.1:18001/healthz"
echo "fault_injection: $(c -X POST -H 'Content-Type: application/json' -d '{"mode":"error"}' http://127.0.0.1:18001/fault_injection) $(body)"
for i in 1 2; do r=$(c http://127.0.0.1:18001/api/v1/worlds); echo "worlds #$i $r source=$(js 'd["cache_source"]')"; done
echo "healthz $(c http://127.0.0.1:18001/healthz) $(body)"
docker rm -f p2-api-bypass >/dev/null

hdr "X1. DB 중단 (docker stop p2-db) — 캐시 키 삭제 후 측정"
docker exec p2-valkey valkey-cli DEL worlds:all manifest:latest >/dev/null
docker stop p2-db >/dev/null
for i in 1 2 3; do T=$(now); r=$(c "$B/api/v1/worlds"); echo "worlds #$i $r $(body) $(ms "$T")ms"; done
T=$(now); r=$(c "$B/healthz"); echo "healthz $r $(ms "$T")ms $(body)"
docker start p2-db >/dev/null; T=$(now)
echo "DB 재기동 후 IP 동일: $([ "$(docker inspect -f '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' p2-db)" = "$DBIP" ] && echo yes || echo no)"
for _ in $(seq 1 90); do [ "$(c "$B/api/v1/worlds")" = "200" ] && break; sleep 0.5; done
echo "DB 재기동 → worlds 200 복귀까지 $(ms "$T")ms source=$(js 'd["cache_source"]')"

hdr "X2. Valkey 무응답 (docker pause p2-valkey)"
c "$B/api/v1/worlds" >/dev/null; docker pause p2-valkey >/dev/null
for i in 1 2 3; do T=$(now); r=$(c "$B/api/v1/worlds"); echo "worlds #$i $r source=$(js 'd["cache_source"]') $(ms "$T")ms"; done
T=$(now); r=$(c "$B/healthz"); echo "healthz $r $(ms "$T")ms $(body)"
echo "fault all: $(fault '{"mode":"error","scope":"all","duration_s":5}') $(body)"
docker unpause p2-valkey >/dev/null; sleep 6
for i in 1 2; do r=$(c "$B/api/v1/worlds"); echo "unpause 후 worlds #$i $r source=$(js 'd["cache_source"]')"; done

hdr "X3. Valkey 중지 (docker stop p2-valkey, IP 직접 지정)"
docker stop p2-valkey >/dev/null
for i in 1 2 3; do T=$(now); r=$(c "$B/api/v1/worlds"); echo "worlds #$i $r source=$(js 'd["cache_source"]') $(ms "$T")ms"; done
T=$(now); r=$(c "$B/healthz"); echo "healthz $r $(ms "$T")ms $(body)"

hdr "S1. 컨테이너 로그에 더미 시크릿 값 노출 여부"
LOG=$(docker logs p2-api 2>&1)
echo "로그 줄 수: $(echo "$LOG" | wc -l), DB_PASSWORD 일치: $(echo "$LOG" | grep -c "$DB_PW"), SIGNING_KEY 일치: $(echo "$LOG" | grep -c "$SK"), DEPLOY_TOKEN 일치: $(echo "$LOG" | grep -c "$TK")"
echo "$LOG" | grep -E 'GET|POST' | tail -3
hdr "완료 (trap으로 컨테이너·네트워크·임시 폴더 정리)"
