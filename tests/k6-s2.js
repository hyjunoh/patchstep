// Patchstep(패치스텝) P4-상 S2 성장 시나리오 k6 부하 시험 스크립트
// - 실행 예시: TARGET_URL="http://{{EDGE_IP}}" k6 run --quiet tests/k6-s2.js
// - 부하 모델: ramping-arrival-rate 단일 시나리오 (VU 상한 120, 사전 할당 120)
//   0 -> 40 -> 120 -> 240 -> 480 RPS (각 1분 램프) -> 480 RPS 3분 유지(peak) -> 30초 감소(down)
// - 대상 경로: /api/v1/manifest 80%, /api/v1/worlds 20%
// - 대상 주소·응답 헤더 원문은 코드와 출력에 남기지 않는다.

import http from 'k6/http';
import exec from 'k6/execution';
import { Counter } from 'k6/metrics';

// 대상 주소는 환경변수 TARGET_URL로만 받는다(끝 슬래시 제거).
const TARGET_URL = (__ENV.TARGET_URL || '').trim().replace(/\/+$/, '');
if (!TARGET_URL || !/^https?:\/\/[^/\s]+/.test(TARGET_URL)) {
  throw new Error('TARGET_URL 환경변수가 필요합니다 (http:// 또는 https:// 형식).');
}

// 시나리오 시작 기준 단계 경계(ms) 및 피크 유지 시간(초)
// - ramp: 0 ~ 240s (4분: 0->40->120->240->480 RPS)
// - peak: 240s ~ 420s (3분 = 180s: 480 RPS 유지)
// - down: 420s ~ 450s (30초: 480->0 RPS 감소)
const RAMP_END_MS = 240 * 1000;
const PEAK_END_MS = 420 * 1000;
const PEAK_DURATION_S = 180;

// 응답 헤더 X-Cache-Status 값별 카운터(Nginx $upstream_cache_status + 없음/기타)
const CACHE_STATUS_KEYS = [
  'HIT',
  'MISS',
  'EXPIRED',
  'STALE',
  'UPDATING',
  'REVALIDATED',
  'BYPASS',
  'NONE',
  'OTHER',
];

const cacheStatusCounters = {
  HIT: new Counter('x_cache_status_hit'),
  MISS: new Counter('x_cache_status_miss'),
  EXPIRED: new Counter('x_cache_status_expired'),
  STALE: new Counter('x_cache_status_stale'),
  UPDATING: new Counter('x_cache_status_updating'),
  REVALIDATED: new Counter('x_cache_status_revalidated'),
  BYPASS: new Counter('x_cache_status_bypass'),
  NONE: new Counter('x_cache_status_none'),
  OTHER: new Counter('x_cache_status_other'),
};

const peakCacheStatusCounters = {
  HIT: new Counter('peak_x_cache_status_hit'),
  MISS: new Counter('peak_x_cache_status_miss'),
  EXPIRED: new Counter('peak_x_cache_status_expired'),
  STALE: new Counter('peak_x_cache_status_stale'),
  UPDATING: new Counter('peak_x_cache_status_updating'),
  REVALIDATED: new Counter('peak_x_cache_status_revalidated'),
  BYPASS: new Counter('peak_x_cache_status_bypass'),
  NONE: new Counter('peak_x_cache_status_none'),
  OTHER: new Counter('peak_x_cache_status_other'),
};

// 앱 응답 JSON의 cache_source 필드 값별 카운터 (app/main.py: "valkey" | "db")
// 참고: Nginx L1 캐시 HIT 응답도 최초 원천의 cache_source 값을 그대로 포함한다.
const CACHE_SOURCE_KEYS = ['valkey', 'db', 'none', 'other'];

const cacheSourceCounters = {
  valkey: new Counter('cache_source_valkey'),
  db: new Counter('cache_source_db'),
  none: new Counter('cache_source_none'),
  other: new Counter('cache_source_other'),
};

const peakCacheSourceCounters = {
  valkey: new Counter('peak_cache_source_valkey'),
  db: new Counter('peak_cache_source_db'),
  none: new Counter('peak_cache_source_none'),
  other: new Counter('peak_cache_source_other'),
};

// HTTP 상태 코드 계열별 카운터(0은 타임아웃·연결 실패)
const STATUS_CLASS_KEYS = ['2xx', '4xx', '5xx', '0', 'other'];

const statusClassCounters = {
  '2xx': new Counter('http_status_2xx'),
  '4xx': new Counter('http_status_4xx'),
  '5xx': new Counter('http_status_5xx'),
  '0': new Counter('http_status_0'),
  other: new Counter('http_status_other'),
};

const peakStatusClassCounters = {
  '2xx': new Counter('peak_http_status_2xx'),
  '4xx': new Counter('peak_http_status_4xx'),
  '5xx': new Counter('peak_http_status_5xx'),
  '0': new Counter('peak_http_status_0'),
  other: new Counter('peak_http_status_other'),
};

// 본문 JSON 파싱 실패, 엔드포인트별, 피크 구간 총 요청 수 카운터
const bodyParseFailedCounter = new Counter('body_parse_failed');
const peakBodyParseFailedCounter = new Counter('peak_body_parse_failed');
const endpointManifestCounter = new Counter('endpoint_manifest');
const endpointWorldsCounter = new Counter('endpoint_worlds');
const peakEndpointManifestCounter = new Counter('peak_endpoint_manifest');
const peakEndpointWorldsCounter = new Counter('peak_endpoint_worlds');
const peakRequestsCounter = new Counter('peak_requests');

export const options = {
  // 응답 JSON의 cache_source 필드를 파싱해야 하므로 응답 본문을 버리지 않는다(기본값 유지).

  // handleSummary에서 p50(med)·p90·p95·p99를 모두 읽기 위해 명시적으로 지정한다.
  summaryTrendStats: ['avg', 'min', 'med', 'p(90)', 'p(95)', 'p(99)', 'max'],

  scenarios: {
    s2_growth: {
      executor: 'ramping-arrival-rate',
      startRate: 0,
      timeUnit: '1s',
      preAllocatedVUs: 120,
      maxVUs: 120,
      gracefulStop: '10s',
      stages: [
        { duration: '1m', target: 40 },
        { duration: '1m', target: 120 },
        { duration: '1m', target: 240 },
        { duration: '1m', target: 480 },
        { duration: '3m', target: 480 },
        { duration: '30s', target: 0 },
      ],
    },
  },

  // 판정 기록용 임계값(abortOnFail 미설정 — 개선 전 임계값 초과 시에도 시험을 끝까지 수행)
  thresholds: {
    'http_req_duration{phase:peak}': ['p(95)<250'],
    'http_req_failed{phase:peak}': ['rate<0.005'],
    http_req_failed: ['rate<0.005'],
    // 실패 응답은 전체 p95를 양쪽으로 흔든다: 연결 거부·재설정·즉시 5xx는 0에 가까운 시간으로 p95를 낮추고,
    // 2초 타임아웃은 약 2,000ms로 p95를 올린다. 그래서 성공 응답(2xx·3xx)만의 피크 p95도 따로 남긴다
    // (Claude 추가, k6 2.4.0 다중 태그 하위 지표 노출 확인). 피크 2xx가 0건이면 요약에서 null(N/A)로 둔다(교차 검토 H-10).
    'http_req_duration{phase:peak,expected_response:true}': ['p(95)<250'],
  },
};

// 응답 헤더를 대소문자 구분 없이 조회한다.
function getHeaderInsensitive(headers, lowerName) {
  if (!headers) {
    return '';
  }
  const keys = Object.keys(headers);
  for (let i = 0; i < keys.length; i += 1) {
    if (keys[i].toLowerCase() === lowerName) {
      const value = headers[keys[i]];
      return Array.isArray(value) ? String(value[0] || '') : String(value || '');
    }
  }
  return '';
}

// X-Cache-Status 값을 정해진 버킷 키로 정규화한다(원문 문자열은 저장하지 않음).
function normalizeCacheStatus(rawValue) {
  const trimmed = rawValue.trim().toUpperCase();
  if (!trimmed) {
    return 'NONE';
  }
  if (Object.prototype.hasOwnProperty.call(cacheStatusCounters, trimmed) && trimmed !== 'NONE' && trimmed !== 'OTHER') {
    return trimmed;
  }
  return 'OTHER';
}

// HTTP 상태 코드를 2xx·4xx·5xx·0·other 계열로 분류한다.
function classifyStatus(status) {
  if (status === 0) {
    return '0';
  }
  if (status >= 200 && status < 300) {
    return '2xx';
  }
  if (status >= 400 && status < 500) {
    return '4xx';
  }
  if (status >= 500 && status < 600) {
    return '5xx';
  }
  return 'other';
}

// 전체 카운터와 피크 구간 전용 카운터를 함께 기록한다(모든 샘플에 phase·endpoint 태그 부여).
function recordCounter(totalCounter, peakCounter, isPeak, tags) {
  totalCounter.add(1, tags);
  if (isPeak) {
    peakCounter.add(1, tags);
  }
}

export default function () {
  // 시나리오 시작 시각 기준 경과 시간으로 phase 태그를 판별한다.
  const elapsedMs = Date.now() - exec.scenario.startTime;
  let phase = 'ramp';
  if (elapsedMs >= PEAK_END_MS) {
    phase = 'down';
  } else if (elapsedMs >= RAMP_END_MS) {
    phase = 'peak';
  }
  const isPeak = phase === 'peak';

  // 경로 가중 선택: /api/v1/manifest 80%, /api/v1/worlds 20%
  const isManifest = Math.random() < 0.8;
  const endpoint = isManifest ? 'manifest' : 'worlds';
  const path = isManifest ? '/api/v1/manifest' : '/api/v1/worlds';
  const metricTags = { phase, endpoint };

  const res = http.get(`${TARGET_URL}${path}`, {
    timeout: '2s',
    tags: {
      phase,
      endpoint,
      name: path,
    },
  });

  if (isPeak) {
    peakRequestsCounter.add(1, metricTags);
  }
  if (isManifest) {
    recordCounter(endpointManifestCounter, peakEndpointManifestCounter, isPeak, metricTags);
  } else {
    recordCounter(endpointWorldsCounter, peakEndpointWorldsCounter, isPeak, metricTags);
  }

  // 상태 코드 계열 기록
  const status = typeof res.status === 'number' ? res.status : 0;
  const statusClass = classifyStatus(status);
  recordCounter(statusClassCounters[statusClass], peakStatusClassCounters[statusClass], isPeak, metricTags);

  // Nginx X-Cache-Status 헤더 기록
  const rawCacheStatus = getHeaderInsensitive(res.headers, 'x-cache-status');
  const cacheStatusKey = normalizeCacheStatus(rawCacheStatus);
  recordCounter(cacheStatusCounters[cacheStatusKey], peakCacheStatusCounters[cacheStatusKey], isPeak, metricTags);

  // 앱 응답 JSON의 cache_source 필드 파싱(연결 실패 status=0은 본문 없음으로 처리)
  let cacheSourceKey = 'none';
  if (status > 0) {
    if (typeof res.body === 'string' && res.body.length > 0) {
      try {
        const parsed = JSON.parse(res.body);
        if (parsed && typeof parsed === 'object' && typeof parsed.cache_source === 'string' && parsed.cache_source.length > 0) {
          const normalizedSource = parsed.cache_source.trim().toLowerCase();
          cacheSourceKey = normalizedSource === 'valkey' || normalizedSource === 'db' ? normalizedSource : 'other';
        }
      } catch (_err) {
        recordCounter(bodyParseFailedCounter, peakBodyParseFailedCounter, isPeak, metricTags);
      }
    } else {
      recordCounter(bodyParseFailedCounter, peakBodyParseFailedCounter, isPeak, metricTags);
    }
  }
  recordCounter(cacheSourceCounters[cacheSourceKey], peakCacheSourceCounters[cacheSourceKey], isPeak, metricTags);
}

// 요약 지표 읽기 도우미 함수들
function getCounterValue(data, name) {
  const metric = data.metrics && data.metrics[name];
  if (!metric || !metric.values || typeof metric.values.count !== 'number') {
    return 0;
  }
  return metric.values.count;
}

function getRateValue(data, name) {
  const metric = data.metrics && data.metrics[name];
  if (!metric || !metric.values) {
    return null;
  }
  if (typeof metric.values.rate === 'number' && Number.isFinite(metric.values.rate)) {
    return metric.values.rate;
  }
  if (typeof metric.values.value === 'number' && Number.isFinite(metric.values.value)) {
    return metric.values.value;
  }
  return null;
}

function getGaugeMax(data, name) {
  const metric = data.metrics && data.metrics[name];
  if (!metric || !metric.values) {
    return 0;
  }
  if (typeof metric.values.max === 'number' && Number.isFinite(metric.values.max)) {
    return metric.values.max;
  }
  if (typeof metric.values.value === 'number' && Number.isFinite(metric.values.value)) {
    return metric.values.value;
  }
  return 0;
}

function roundTo(value, digits) {
  if (typeof value !== 'number' || !Number.isFinite(value)) {
    return null;
  }
  return Number(value.toFixed(digits));
}

function extractDurationMs(data, name) {
  const values = data.metrics && data.metrics[name] && data.metrics[name].values ? data.metrics[name].values : {};
  return {
    p50: roundTo(values.med, 2),
    p90: roundTo(values['p(90)'], 2),
    p95: roundTo(values['p(95)'], 2),
    p99: roundTo(values['p(99)'], 2),
  };
}

function collectBucketCounts(data, keys, prefix) {
  const result = {};
  for (let i = 0; i < keys.length; i += 1) {
    const key = keys[i];
    result[key] = getCounterValue(data, `${prefix}${key.toLowerCase()}`);
  }
  return result;
}

function formatNum(value, digits) {
  if (typeof value !== 'number' || !Number.isFinite(value)) {
    return 'N/A';
  }
  return value.toFixed(digits);
}

export function handleSummary(data) {
  const totalDurationS =
    data.state && typeof data.state.testRunDurationMs === 'number' ? data.state.testRunDurationMs / 1000 : 0;
  const actualPeakDurationS = Math.min(PEAK_DURATION_S, Math.max(0, totalDurationS - RAMP_END_MS / 1000));

  const overallRequests = getCounterValue(data, 'http_reqs');
  const httpReqsRate = getRateValue(data, 'http_reqs');
  const overallAvgRpsRaw =
    httpReqsRate !== null ? httpReqsRate : totalDurationS > 0 ? overallRequests / totalDurationS : 0;

  const peakRequests = getCounterValue(data, 'peak_requests');
  const peakAvgRpsRaw = actualPeakDurationS > 0 ? peakRequests / actualPeakDurationS : 0;

  const overallDuration = extractDurationMs(data, 'http_req_duration');
  const peakDuration = extractDurationMs(data, 'http_req_duration{phase:peak}');
  // 표본이 없으면 k6가 0을 채우므로(탐침 확인) 피크 2xx가 0건이면 null로 둔다.
  const peakDurationOk =
    getCounterValue(data, 'peak_http_status_2xx') > 0
      ? extractDurationMs(data, 'http_req_duration{phase:peak,expected_response:true}')
      : { p50: null, p90: null, p95: null, p99: null };

  const overallFailedRate = roundTo(getRateValue(data, 'http_req_failed'), 6);
  const peakFailedRate = roundTo(getRateValue(data, 'http_req_failed{phase:peak}'), 6);

  const droppedIterations = getCounterValue(data, 'dropped_iterations');
  const vusMax = getGaugeMax(data, 'vus_max');

  // 임계값 통과 여부 집계
  const thresholdChecks = {};
  let allThresholdsPassed = true;
  const metricNames = Object.keys(data.metrics || {});
  for (let i = 0; i < metricNames.length; i += 1) {
    const metricName = metricNames[i];
    const metricObj = data.metrics[metricName];
    if (!metricObj || !metricObj.thresholds) {
      continue;
    }
    const exprs = Object.keys(metricObj.thresholds);
    for (let j = 0; j < exprs.length; j += 1) {
      const expr = exprs[j];
      const ok = Boolean(metricObj.thresholds[expr] && metricObj.thresholds[expr].ok);
      thresholdChecks[`${metricName}:${expr}`] = ok;
      if (!ok) {
        allThresholdsPassed = false;
      }
    }
  }

  const summary = {
    scenario: 's2_growth',
    duration_s: roundTo(totalDurationS, 2),
    peak_duration_s: roundTo(actualPeakDurationS, 2),
    vus_max: vusMax,
    dropped_iterations: droppedIterations,
    endpoints: {
      overall: {
        manifest: getCounterValue(data, 'endpoint_manifest'),
        worlds: getCounterValue(data, 'endpoint_worlds'),
      },
      peak: {
        manifest: getCounterValue(data, 'peak_endpoint_manifest'),
        worlds: getCounterValue(data, 'peak_endpoint_worlds'),
      },
    },
    overall: {
      requests: overallRequests,
      avg_rps: roundTo(overallAvgRpsRaw, 2),
      duration_ms: overallDuration,
      failed_rate: overallFailedRate,
      status: collectBucketCounts(data, STATUS_CLASS_KEYS, 'http_status_'),
      x_cache_status: collectBucketCounts(data, CACHE_STATUS_KEYS, 'x_cache_status_'),
      cache_source: collectBucketCounts(data, CACHE_SOURCE_KEYS, 'cache_source_'),
      body_parse_failed: getCounterValue(data, 'body_parse_failed'),
    },
    peak: {
      requests: peakRequests,
      avg_rps: roundTo(peakAvgRpsRaw, 2),
      duration_ms: peakDuration,
      duration_ok_ms: peakDurationOk,
      failed_rate: peakFailedRate,
      status: collectBucketCounts(data, STATUS_CLASS_KEYS, 'peak_http_status_'),
      x_cache_status: collectBucketCounts(data, CACHE_STATUS_KEYS, 'peak_x_cache_status_'),
      cache_source: collectBucketCounts(data, CACHE_SOURCE_KEYS, 'peak_cache_source_'),
      body_parse_failed: getCounterValue(data, 'peak_body_parse_failed'),
    },
    thresholds: {
      all_passed: allThresholdsPassed,
      checks: thresholdChecks,
    },
  };

  // 사람이 바로 읽을 짧은 한국어 요약 + 마지막 줄 기계 판독용 JSON
  const lines = [
    '=== Patchstep S2 성장 시나리오 k6 요약 ===',
    `실행시간: ${formatNum(summary.duration_s, 1)}초 (피크 ${formatNum(summary.peak_duration_s, 1)}초) | vus_max=${vusMax} | dropped_iterations=${droppedIterations}`,
    `[전체] 요청=${summary.overall.requests}건 | 평균RPS=${formatNum(summary.overall.avg_rps, 1)} | p50=${formatNum(overallDuration.p50, 1)}ms p90=${formatNum(overallDuration.p90, 1)}ms p95=${formatNum(overallDuration.p95, 1)}ms p99=${formatNum(overallDuration.p99, 1)}ms | 실패율=${overallFailedRate !== null ? formatNum(overallFailedRate * 100, 3) : 'N/A'}%`,
    `[피크] 요청=${summary.peak.requests}건 | 평균RPS=${formatNum(summary.peak.avg_rps, 1)} | p50=${formatNum(peakDuration.p50, 1)}ms p90=${formatNum(peakDuration.p90, 1)}ms p95=${formatNum(peakDuration.p95, 1)}ms p99=${formatNum(peakDuration.p99, 1)}ms | 실패율=${peakFailedRate !== null ? formatNum(peakFailedRate * 100, 3) : 'N/A'}%`,
    `[피크 성공 응답만] p50=${formatNum(peakDurationOk.p50, 1)}ms p90=${formatNum(peakDurationOk.p90, 1)}ms p95=${formatNum(peakDurationOk.p95, 1)}ms p99=${formatNum(peakDurationOk.p99, 1)}ms`,
    `[피크 상태] 2xx=${summary.peak.status['2xx']} 4xx=${summary.peak.status['4xx']} 5xx=${summary.peak.status['5xx']} 연결실패(0)=${summary.peak.status['0']} 본문파싱실패=${summary.peak.body_parse_failed}`,
    `[피크 캐시] X-Cache-Status(HIT=${summary.peak.x_cache_status.HIT} MISS=${summary.peak.x_cache_status.MISS} EXPIRED=${summary.peak.x_cache_status.EXPIRED} STALE=${summary.peak.x_cache_status.STALE} NONE=${summary.peak.x_cache_status.NONE}) | cache_source(valkey=${summary.peak.cache_source.valkey} db=${summary.peak.cache_source.db} none=${summary.peak.cache_source.none})`,
    `[임계값] 전체판정=${allThresholdsPassed ? 'PASS' : 'FAIL'} (${Object.keys(thresholdChecks).map((k) => `${k}=${thresholdChecks[k] ? 'PASS' : 'FAIL'}`).join(', ')})`,
    `K6_SUMMARY_JSON ${JSON.stringify(summary)}`,
  ];

  // 기본 k6 텍스트 요약은 출력하지 않는다.
  return {
    stdout: `${lines.join('\n')}\n`,
  };
}
