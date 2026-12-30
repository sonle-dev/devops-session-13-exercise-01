#!/usr/bin/env bash
# Backend chạy thẳng trên máy Host (java -jar), Prometheus chạy trong Docker.
set -euo pipefail
cd "$(dirname "$0")"
export MSYS_NO_PATHCONV=1
NUL=/dev/null; [[ -z ${WINDIR:-} ]] || NUL=nul
fail() { echo "FAIL: $1"; exit 1; }
P=s13e1; JPID=
cleanup() { docker rm -f $P >/dev/null 2>&1 || true; [[ -z $JPID ]] || kill $JPID 2>/dev/null || true; }
trap cleanup EXIT
HERE=$(pwd -W 2>/dev/null || pwd)

(cd backend && sh ./gradlew -q bootJar)
# 127.0.0.1 đủ dùng với Docker Desktop. Trên Linux phải để 0.0.0.0.
java -jar backend/build/libs/ecommerce-api-1.0.0.jar --server.address="${BIND:-127.0.0.1}" >/dev/null 2>&1 & JPID=$!
curl -s --retry 30 --retry-all-errors --retry-delay 1 >/dev/null http://127.0.0.1:8080/actuator/health
echo "== Backend trên Host: /actuator/prometheus $(curl -s -o "$NUL" -w '%{http_code}' http://127.0.0.1:8080/actuator/prometheus), /metrics $(curl -s -o "$NUL" -w '%{http_code}' http://127.0.0.1:8080/metrics)"

run() { # tên, file cấu hình, trạng thái mong đợi
  docker rm -f $P >/dev/null 2>&1 || true
  docker run -d --name $P --add-host host.docker.internal:host-gateway -p 127.0.0.1:9191:9090 \
    -v "$HERE/$2:/etc/prometheus/prometheus.yml:ro" prom/prometheus:latest >/dev/null
  local j= i
  for i in $(seq 40); do
    j=$(curl -s http://127.0.0.1:9191/api/v1/targets || true)
    [[ $j == *'"health":"up"'* || $j == *'"health":"down"'* ]] && break; sleep 1
  done
  echo "== $1"
  grep -oE '"(scrapeUrl|lastError|health)":"([^"\\]|\\.)*"' <<<"$j"
  [[ $j == *"\"health\":\"$3\""* ]] || fail "mong đợi $3"
}
run "1. Cấu hình cũ: localhost:8080" test/1-legacy.yml down
[[ $(curl -s http://127.0.0.1:9191/api/v1/targets) == *"connection refused"* ]] || fail "không phải connection refused"
run "2. Sửa target, quên metrics_path" test/2-thieu-metrics-path.yml down
[[ $(curl -s http://127.0.0.1:9191/api/v1/targets) == *"404"* ]] || fail "không phải 404"
run "3. Bản nộp: prometheus.yml" prometheus.yml up
docker exec $P promtool check config /etc/prometheus/prometheus.yml
docker exec $P promtool query instant http://localhost:9090 'sum by (area) (jvm_memory_used_bytes)'
echo "== PASS"
