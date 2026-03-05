#!/usr/bin/env bash
# Install OpenTelemetry Operator CRDs only (cluster has no CRDs; we install them separately).
# Run this once before installing the operator with Helm (install.sh uses crds.create: false).
set -e

CHART_NAME="opentelemetry-operator"
REPO_NAME="open-telemetry"
REPO_URL="https://open-telemetry.github.io/opentelemetry-helm-charts"
TMP_DIR="${TMP_DIR:-/tmp/otel-operator-crds}"

echo "Adding Helm repo..."
helm repo add "$REPO_NAME" "$REPO_URL"
helm repo update

echo "Pulling chart to extract CRDs..."
mkdir -p "$TMP_DIR"
helm pull "$REPO_NAME/$CHART_NAME" --untar --untardir "$TMP_DIR"

CRDS_DIR="$TMP_DIR/$CHART_NAME/crds"
if [ ! -d "$CRDS_DIR" ]; then
  # Some chart versions put CRDs in charts/opentelemetry-operator/crds
  CRDS_DIR="$TMP_DIR/$CHART_NAME/charts/opentelemetry-operator/crds"
fi
if [ ! -d "$CRDS_DIR" ]; then
  echo "CRDs directory not found under $TMP_DIR. Applying from chart templates..."
  helm template crds-only "$TMP_DIR/$CHART_NAME" --show-only templates/crds.yaml 2>/dev/null | kubectl apply -f - || true
else
  echo "Applying CRDs from $CRDS_DIR..."
  kubectl apply -f "$CRDS_DIR/"
fi

echo "CRDs installed. You can remove $TMP_DIR if desired."
echo "Next: run ./install.sh to install the OpenTelemetry Operator (Helm will skip CRD creation)."
