#!/usr/bin/env bash
# Install OpenTelemetry Operator in hawk-monitor (cert-manager + ClusterIssuer for webhooks). CRDs not created by Helm.
# Prerequisites: run ./install-crds.sh first; cert-manager available; ClusterIssuer name set in values-certmanager.yaml.
set -e

# Dynatrace / OpenTelemetry Operator in hawk-monitor (ClusterIssuer is cluster-scoped).
OPERATOR_NS="${OPERATOR_NS:-hawk-monitor}"
COLLECTOR_NS="${COLLECTOR_NS:-hawk-monitor}"

echo "Checking for OpenTelemetry CRDs (Helm is configured with crds.create: false)..."
if ! kubectl get crd opentelemetrycollectors.opentelemetry.io &>/dev/null; then
  echo "CRDs not found. Install them first: ./install-crds.sh"
  exit 1
fi

echo "Adding Helm repo..."
helm repo add open-telemetry https://open-telemetry.github.io/opentelemetry-helm-charts
helm repo update

echo "Installing OpenTelemetry Operator (cert-manager for webhooks)..."
helm upgrade -i opentelemetry-operator open-telemetry/opentelemetry-operator \
  --namespace "$OPERATOR_NS" \
  --create-namespace \
  -f "$(dirname "$0")/values-certmanager.yaml"

echo "Waiting for operator to be ready..."
kubectl wait --for=condition=available --timeout=120s deployment/opentelemetry-operator -n "$OPERATOR_NS" 2>/dev/null || true
echo "Operator running in namespace: $OPERATOR_NS"

echo ""
echo "Next steps:"
echo "1. Edit dynatrace-credentials-secret.yaml (DT_ENDPOINT, DT_API_TOKEN, namespace)."
echo "2. kubectl apply -f dynatrace-credentials-secret.yaml"
echo "3. Set COLLECTOR_NS if needed, then: kubectl apply -f dynatrace-collector-metrics.yaml"
echo "   (Ensure dynatrace-collector-metrics.yaml metadata.namespace matches the secret namespace.)"
echo ""
echo "Ensure your ClusterIssuer name in values-certmanager.yaml (admissionWebhooks.certManager.issuerRef.name) matches the one in the cluster: kubectl get clusterissuer"
