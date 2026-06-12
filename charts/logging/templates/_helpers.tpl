{{/*
Expand the chart name.
*/}}
{{- define "logging.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Create a default fully qualified app name.
*/}}
{{- define "logging.fullname" -}}
{{- if .Values.fullnameOverride }}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- $name := default .Chart.Name .Values.nameOverride }}
{{- if contains $name .Release.Name }}
{{- .Release.Name | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" }}
{{- end }}
{{- end }}
{{- end }}

{{/*
Chart label.
*/}}
{{- define "logging.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Common labels.
*/}}
{{- define "logging.labels" -}}
helm.sh/chart: {{ include "logging.chart" . }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
Zookeeper service name (headless).
*/}}
{{- define "logging.zookeeper.headlessSvc" -}}
{{- printf "%s-zookeeper-headless" .Release.Name }}
{{- end }}

{{/*
Zookeeper connect string.
*/}}
{{- define "logging.zookeeperConnect" -}}
{{- $replicas := .Values.zookeeper.replicaCount | int }}
{{- $release := .Release.Name }}
{{- $port := .Values.zookeeper.service.port | toString }}
{{- $svc := include "logging.zookeeper.headlessSvc" . }}
{{- $ns := .Values.global.namespace }}
{{- $result := list }}
{{- range $i, $e := until $replicas }}
{{- $result = append $result (printf "%s-zookeeper-%d.%s.%s.svc.cluster.local:%s" $release $i $svc $ns $port) }}
{{- end }}
{{- join "," $result }}
{{- end }}

{{/*
Zookeeper servers string for ZOO_SERVERS env var.
*/}}
{{- define "logging.zookeeperServers" -}}
{{- $replicas := .Values.zookeeper.replicaCount | int }}
{{- $release := .Release.Name }}
{{- $svc := printf "%s-zookeeper-headless" .Release.Name }}
{{- $ns := .Values.global.namespace }}
{{- $result := list }}
{{- range $i, $e := until $replicas }}
{{- $result = append $result (printf "server.%d=%s-zookeeper-%d.%s.%s.svc.cluster.local:2888:3888;2181" (add1 $i) $release $i $svc $ns) }}
{{- end }}
{{- join " " $result }}
{{- end }}

{{/*
Kafka bootstrap servers string.
Returns external address when kafka.enabled=false.
*/}}
{{- define "logging.kafkaBootstrap" -}}
{{- if .Values.kafka.enabled }}
{{- $replicas := .Values.kafka.replicaCount | int }}
{{- $release := .Release.Name }}
{{- $port := .Values.kafka.service.port | toString }}
{{- $svc := printf "%s-kafka-headless" .Release.Name }}
{{- $ns := .Values.global.namespace }}
{{- $result := list }}
{{- range $i, $e := until $replicas }}
{{- $result = append $result (printf "%s-kafka-%d.%s.%s.svc.cluster.local:%s" $release $i $svc $ns $port) }}
{{- end }}
{{- join "," $result }}
{{- else }}
{{- .Values.kafka.external.bootstrapServers }}
{{- end }}
{{- end }}

{{/*
Fluent Bit service account name.
*/}}
{{- define "logging.fluentBit.serviceAccountName" -}}
{{- if .Values.fluentBit.serviceAccount.create }}
{{- default (printf "%s-fluent-bit" .Release.Name) .Values.fluentBit.serviceAccount.name }}
{{- else }}
{{- default "default" .Values.fluentBit.serviceAccount.name }}
{{- end }}
{{- end }}
