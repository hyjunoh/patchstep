#!/usr/bin/env python3
"""S1 curl 루프 로그(time_utc,http_code,time_total_s)와 timeline.csv로 장애 구간 수치를 요약한다.

사용: python scripts/s1-summary.py <curl 로그> [--timeline scenarios/S1-outage/timeline.csv] [--filter "S1-1 후"] [--inject-row N]
- 감지: 첫 비 200 응답 시각
- 복구: 마지막 비 200 다음의 첫 200 응답 시각(이후 끝까지 200 유지)
- 중단 시간: 감지 ~ 복구, 주입 기준 복구 시간(RTO 실측): 주입 ~ 복구
"""
import argparse
import csv
from collections import Counter
from datetime import datetime, timezone


def ts(s: str) -> datetime:
    s = s.strip().replace("Z", "+00:00")
    return datetime.fromisoformat(s).astimezone(timezone.utc)


def fmt(d: datetime) -> str:
    return d.strftime("%Y-%m-%dT%H:%M:%S.") + f"{d.microsecond // 1000:03d}Z"


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("log")
    ap.add_argument("--timeline")
    ap.add_argument("--inject-row", type=int, default=0, help="timeline의 '주입' 행 중 몇 번째를 쓸지(0부터)")
    ap.add_argument("--filter", default="", help="메모에 이 문자열이 든 timeline 행만 사용")
    a = ap.parse_args()

    with open(a.log, encoding="utf-8") as f:
        raw = list(csv.DictReader(f))
    rows = [(ts(r["time_utc"]), r["http_code"], float(r["time_total_s"])) for r in raw]
    if not rows:
        print("로그 비어 있음")
        return 1
    codes = Counter(c for _, c, _ in rows)
    # P4 S1 stale 비교: 4열 로그(x_cache_status)면 응답 코드 × X-Cache-Status 조합을 함께 센다(3열 로그는 건너뜀).
    if raw and "x_cache_status" in raw[0]:
        combo = Counter(f"{r['http_code']}/{r['x_cache_status'] or '-'}" for r in raw)
        print("응답 코드/X-Cache-Status: " + ", ".join(f"{k} {v}건" for k, v in sorted(combo.items())))
    fails = [i for i, (_, c, _) in enumerate(rows) if c != "200"]
    print(f"요청 {len(rows)}건 ({fmt(rows[0][0])} ~ {fmt(rows[-1][0])}, {(rows[-1][0] - rows[0][0]).total_seconds():.1f}초)")
    print("응답 코드별: " + ", ".join(f"{k} {v}건" for k, v in sorted(codes.items())))
    if not fails:
        print("비 200 없음 — 중단 관찰되지 않음")
        return 0
    first, last = fails[0], fails[-1]
    detect = rows[first][0]
    recover = rows[last + 1][0] if last + 1 < len(rows) else None
    window = rows[first:last + 1]
    wcodes = Counter(c for _, c, _ in window)
    print(f"감지(첫 비 200): {fmt(detect)} ({rows[first][1]})")
    print(f"마지막 비 200  : {fmt(rows[last][0])} ({rows[last][1]})")
    print(f"복구(이후 연속 200 시작): {fmt(recover) if recover else '관찰 안 됨'}")
    if recover:
        print(f"중단 시간(감지~복구): {(recover - detect).total_seconds():.1f}초")
    print(f"중단 구간 요청 {len(window)}건 중 비 200 {sum(v for k, v in wcodes.items() if k != '200')}건: "
          + ", ".join(f"{k} {v}건" for k, v in sorted(wcodes.items())))
    if a.timeline:
        with open(a.timeline, encoding="utf-8") as f:
            tl = [r for r in csv.DictReader(f) if a.filter in (r["note"] or "")]
        inj = [r for r in tl if r["label"] == "주입"]
        for r in tl:
            print(f"timeline {r['time_utc']} {r['label']} {r['note']}")
        if len(inj) > a.inject_row:
            t0 = ts(inj[a.inject_row]["time_utc"])
            print(f"주입 기준: 감지까지 {(detect - t0).total_seconds():.1f}초"
                  + (f", 복구까지 {(recover - t0).total_seconds():.1f}초" if recover else ""))
            for lab in ("완화", "복구"):
                act = [r for r in tl if r["label"] == lab]
                if act and recover:
                    tm = ts(act[-1]["time_utc"])
                    print(f"{lab}(조치 기록 {act[-1]['time_utc']}) 기준: 연속 200 시작까지 {(recover - tm).total_seconds():.1f}초")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
