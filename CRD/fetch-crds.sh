#!/usr/bin/env bash
# Fetch OpenTelemetry Operator CRD YAML files into this folder (for platform team review).
# Does not apply to cluster; only downloads and saves files.
set -e

REPO_NAME="open-telemetry"
REPO_URL="https://open-telemetry.github.io/opentelemetry-helm-charts"
CHART_NAME="opentelemetry-operator"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TMP_DIR="${TMP_DIR:-/tmp/otel-operator-crds-fetch}"

echo "Adding Helm repo..."
helm repo add "$REPO_NAME" "$REPO_URL"
helm repo update

echo "Pulling chart..."
mkdir -p "$TMP_DIR"
helm pull "$REPO_NAME/$CHART_NAME" --untar --untardir "$TMP_DIR"

CRDS_SOURCE="$TMP_DIR/$CHART_NAME/crds"
if [ ! -d "$CRDS_SOURCE" ]; then
  CRDS_SOURCE="$TMP_DIR/$CHART_NAME/charts/opentelemetry-operator/crds"
fi

if [ -d "$CRDS_SOURCE" ]; then
  echo "Copying CRDs to $SCRIPT_DIR ..."
  cp -v "$CRDS_SOURCE"/*.yaml "$SCRIPT_DIR/" 2>/dev/null || cp -v "$CRDS_SOURCE"/*.yml "$SCRIPT_DIR/" 2>/dev/null || true
  ls -la "$SCRIPT_DIR"/*.yaml "$SCRIPT_DIR"/*.yml 2>/dev/null || true
else
  echo "No crds/ dir found; trying to extract from chart templates..."
  helm template crds-only "$TMP_DIR/$CHART_NAME" --show-only templates/crds.yaml 2>/dev/null > "$SCRIPT_DIR/crds-bundle.yaml" || true
  if [ -s "$SCRIPT_DIR/crds-bundle.yaml" ]; then
    echo "Wrote crds-bundle.yaml"
  else
    echo "Could not extract CRDs. Check chart structure or download from: https://github.com/open-telemetry/opentelemetry-operator/releases"
    exit 1
  fi
fi

echo "Done. CRD files are in: $SCRIPT_DIR"
echo "You can remove $TMP_DIR when finished."
