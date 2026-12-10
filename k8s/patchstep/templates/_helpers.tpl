{{/* 차트 이름-버전 라벨 */}}
{{- define "patchstep.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" -}}
{{- end }}

{{/* 모든 리소스 공통 메타데이터 라벨 */}}
{{- define "patchstep.commonLabels" -}}
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/part-of: patchstep
app.kubernetes.io/managed-by: {{ .Release.Service }}
helm.sh/chart: {{ include "patchstep.chart" . }}
{{- end }}

{{/* patchstep-api 셀렉터·전체 라벨 */}}
{{- define "patchstep.apiSelectorLabels" -}}
app.kubernetes.io/name: patchstep-api
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{- define "patchstep.apiLabels" -}}
app.kubernetes.io/name: patchstep-api
{{ include "patchstep.commonLabels" . }}
{{- end }}

{{/* valkey 셀렉터·전체 라벨 */}}
{{- define "patchstep.valkeySelectorLabels" -}}
app.kubernetes.io/name: valkey
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{- define "patchstep.valkeyLabels" -}}
app.kubernetes.io/name: valkey
{{ include "patchstep.commonLabels" . }}
{{- end }}

{{/* mariadb 서비스 라벨 */}}
{{- define "patchstep.mariadbLabels" -}}
app.kubernetes.io/name: mariadb
{{ include "patchstep.commonLabels" . }}
{{- end }}
