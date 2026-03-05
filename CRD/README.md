# CRD and Admission Webhooks – for Platform Team

This folder contains the **Custom Resource Definitions (CRDs)** and **Admission Webhook** specifications for the **OpenTelemetry Operator** used to send metrics to Dynatrace.

## Summary

| Item | Description |
|------|-------------|
| **Operator** | OpenTelemetry Operator (Helm: `open-telemetry/opentelemetry-operator`) |
| **Namespace** | `hawk-monitor` (operator and webhook service) |
| **cert-manager** | ClusterIssuer (cluster-scoped) used for webhook TLS; Certificate in hawk-monitor |
| **CRDs** | Installed separately (not by Helm); see below. |
| **Admission webhooks** | Created by Helm at install time; reference YAML in this folder. |

---

## 1. Custom Resource Definitions (CRDs)

CRDs are **not** created by Helm in our setup (`crds.create: false`). They are installed once via script or manual apply.

### CRDs installed

| CRD | API group | Purpose |
|-----|-----------|--------|
| `opentelemetrycollectors.opentelemetry.io` | opentelemetry.io | Deploy OpenTelemetry/Dynatrace collectors |
| `instrumentations.opentelemetry.io` | opentelemetry.io | Auto-instrumentation for apps |
| `opampbridges.opentelemetry.io` | opentelemetry.io | OpAMP bridge (optional) |
| `targetallocators.opentelemetry.io` | opentelemetry.io | Target allocator (optional) |

### How to get CRD YAML

- **Option A – script (recommended):**  
  From this folder (`CRD/`), run:

  ```bash
  ./fetch-crds.sh
  ```
  That pulls the operator Helm chart and writes the CRD YAML files into this folder. To install those CRDs into the cluster instead, use the parent script: `../install-crds.sh` (from the `opentelemetry-operator` directory).

- **Option B – official release:**  
  CRDs are inside the operator manifest:  
  https://github.com/open-telemetry/opentelemetry-operator/releases (e.g. `opentelemetry-operator.yaml` for a given version).  
  Extract resources with `kind: CustomResourceDefinition` and place them in this folder (or use them as the single source of truth for platform).

- **Option C – Helm chart:**  
  `helm pull open-telemetry/opentelemetry-operator --untar`  
  CRDs are under `opentelemetry-operator/crds/` (or in templates depending on chart version).

After you have the CRD YAMLs, you can hand the `CRD/` folder (or the listed CRD names + versions) to the platform team for review/approval.

---

## 2. Admission Webhooks

The operator registers **MutatingWebhookConfiguration** and **ValidatingWebhookConfiguration** so the API server calls the operator for:

- **Mutation:** `Instrumentation`, `OpenTelemetryCollector`, and **Pods** (for injection).
- **Validation:** create/update/delete of `Instrumentation` and `OpenTelemetryCollector`.

### Our context

- **Webhook service:** `opentelemetry-operator-webhook.hawk-monitor.svc:443`
- **Namespace:** `hawk-monitor`
- **TLS:** cert-manager issues the webhook certificate (ClusterIssuer); Certificate resource in `hawk-monitor`.  
  The webhook configs use `cert-manager.io/inject-ca-from: hawk-monitor/<certificate-name>` so the API server trusts the webhook.

### Files for platform team

- **`admission-webhooks.yaml`** – Rendered reference for the two webhook configurations (mutating and validating) with:
- Namespace: `hawk-monitor`
- Service: `opentelemetry-operator-webhook`
  - Failure policy: `Fail` for CRs, `Ignore` for Pod injection
  - Rules for `opentelemetry.io` (Instrumentation, OpenTelemetryCollector) and core `v1` Pods

Platform can use this to:

- Approve the webhook names and namespaces.
- Check which APIs and operations are hooked (CREATE/UPDATE/DELETE, which resources).
- Align network/policy so the API server can reach `opentelemetry-operator-webhook.hawk-ingress.svc:443`.

**Note:** The live webhook configs are created by Helm at install time; this file is a stable reference. The only runtime-specific part is the CA bundle, which cert-manager injects from the Certificate in `hawk-monitor`. If your Helm chart uses a different Certificate name, the annotation `cert-manager.io/inject-ca-from` will match the actual Certificate (check with `kubectl get certificate -n hawk-monitor` after install).

---

## 3. Certificate (cert-manager) in hawk-monitor

- **Certificate** (created by Helm): in namespace `hawk-monitor`, name typically `opentelemetry-operator-serving-cert` (or as per chart `webhookCertName`).
- **ClusterIssuer:** cluster-scoped (e.g. `platform-selfsigned`); cert-manager uses it to issue the webhook cert.
- **Secret:** Webhook TLS key/cert stored in a secret in `hawk-monitor` (e.g. `opentelemetry-operator-controller-manager-service-cert` or as set in Helm values).

Platform team may need to ensure:

- cert-manager is allowed to create/update Certificate and Secret in `hawk-monitor`.
- ClusterIssuer exists and is allowed to issue.

---

## 4. Quick reference – what to give platform

1. **CRD list:**  
   - `opentelemetrycollectors.opentelemetry.io`  
   - `instrumentations.opentelemetry.io`  
   - `opampbridges.opentelemetry.io`  
   - `targetallocators.opentelemetry.io`  
   Plus the actual CRD YAMLs (from `fetch-crds.sh` or release/chart).

2. **Admission webhooks:**  
   - `admission-webhooks.yaml` in this folder (mutating + validating, namespace `hawk-monitor`, service `opentelemetry-operator-webhook`).

3. **Namespace and TLS:**  
   - Operator and webhook in `hawk-monitor`; TLS via cert-manager and ClusterIssuer.
