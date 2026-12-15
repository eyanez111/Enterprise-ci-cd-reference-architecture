{{- define "application.selector" -}}
app.kubernetes.io/name: application
app.kubernetes.io/instance: {{ .Release.Name | quote }}
{{- end -}}
{{- define "application.image" -}}
{{- if .Values.image.digest -}}
{{ printf "%s@%s" .Values.image.repository .Values.image.digest }}
{{- else -}}
{{ printf "%s:%s" .Values.image.repository .Values.image.tag }}
{{- end -}}
{{- end -}}
{{- define "application.podTemplate" -}}
metadata:
  labels:
    {{- include "application.selector" . | nindent 4 }}
spec:
  automountServiceAccountToken: false
  containers:
    - name: app
      image: {{ include "application.image" . | quote }}
      imagePullPolicy: {{ .Values.image.pullPolicy }}
      ports:
        - name: http
          containerPort: {{ .Values.containerPort }}
      readinessProbe:
        httpGet:
          path: {{ .Values.probes.path | quote }}
          port: http
      livenessProbe:
        httpGet:
          path: {{ .Values.probes.path | quote }}
          port: http
        initialDelaySeconds: 10
      resources:
        {{- toYaml .Values.resources | nindent 8 }}
{{- end -}}
