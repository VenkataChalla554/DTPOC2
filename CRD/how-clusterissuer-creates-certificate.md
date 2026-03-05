# How the ClusterIssuer Creates the Webhook Certificate

This document explains the step-by-step flow of how cert-manager uses your **ClusterIssuer** to create the TLS certificate for the OpenTelemetry Operator admission webhook.

---

## 1. The pieces involved

| Resource | What it is | Who creates it |
|----------|------------|----------------|
| **ClusterIssuer** | A cluster-scoped cert-manager resource that says “I can issue certificates (e.g. self-signed, Let’s Encrypt).” | You / platform team (already exists). |
| **Certificate** | A cert-manager resource that says “I need a TLS cert for these DNS names; issue it using this Issuer/ClusterIssuer and put the result in this Secret.” | **Helm chart** when you install the operator. |
| **Secret** | Kubernetes Secret holding the actual TLS key and cert (and optionally CA). | **cert-manager** when it fulfils the Certificate. |
| **MutatingWebhookConfiguration / ValidatingWebhookConfiguration** | Tell the API server: “When you need to call this webhook, use this service and trust this CA.” | **Helm chart**; the CA in the config is **injected by cert-manager** from the Certificate. |

The **ClusterIssuer** does not “create” the certificate by itself. It is **referenced** by a **Certificate**; cert-manager then uses the ClusterIssuer to **issue** the cert and write it into a **Secret**.

---

## 2. Step-by-step flow

### Step 1: You already have a ClusterIssuer

- **ClusterIssuer** is cluster-scoped (no namespace).
- Example: `platform-selfsigned` with `spec.selfSigned: {}`.
- cert-manager controller watches ClusterIssuers and can use them to sign certificates for any namespace.

```yaml
# Example (you already have something like this)
apiVersion: cert-manager.io/v1
kind: ClusterIssuer
metadata:
  name: platform-selfsigned
spec:
  selfSigned: {}
```

### Step 2: You install the OpenTelemetry Operator with Helm

- You set in values: `admissionWebhooks.certManager.enabled: true` and `issuerRef: { kind: ClusterIssuer, name: platform-selfsigned }`.
- Helm installs the operator in **hawk-monitor** and, as part of that, creates a **Certificate** resource in **hawk-monitor**.

Conceptually, the chart creates something like:

```yaml
apiVersion: cert-manager.io/v1
kind: Certificate
metadata:
  name: opentelemetry-operator-serving-cert   # or similar (chart decides the name)
  namespace: hawk-monitor
spec:
  secretName: opentelemetry-operator-controller-manager-service-cert   # where to store the cert
  issuerRef:
    kind: ClusterIssuer
    name: platform-selfsigned    # <-- your existing ClusterIssuer
  dnsNames:
    - opentelemetry-operator-webhook.hawk-monitor.svc
    - opentelemetry-operator-webhook.hawk-monitor.svc.cluster.local
```

So: **Helm creates the Certificate**. The Certificate’s `issuerRef` points at your **ClusterIssuer**.

### Step 3: cert-manager sees the Certificate and uses the ClusterIssuer

- The **cert-manager** controller watches **Certificate** resources in all namespaces.
- It sees the new Certificate in **hawk-monitor**.
- It looks at `spec.issuerRef`: `kind: ClusterIssuer`, `name: platform-selfsigned`.
- It finds that **ClusterIssuer** (cluster-scoped, so it can be used from any namespace).
- The ClusterIssuer’s type (e.g. `selfSigned`) tells cert-manager how to create the cert:
  - For **selfSigned**: cert-manager generates a CA and a server cert (or just a self-signed server cert), both valid for the `dnsNames` on the Certificate.
- cert-manager then:
  1. **Creates the private key and certificate** (and CA if needed).
  2. **Writes them into the Secret** named in `spec.secretName` in the **same namespace as the Certificate** (hawk-monitor).

So: **ClusterIssuer** is the “authority” that cert-manager uses to **issue** the cert; the **Certificate** resource is the “request” that triggers that issuance and says where to store the result (the Secret).

### Step 4: Webhook configs get the CA injected

- The Helm chart also creates **MutatingWebhookConfiguration** and **ValidatingWebhookConfiguration**.
- They contain an annotation, for example:
  ```yaml
  cert-manager.io/inject-ca-from: hawk-monitor/opentelemetry-operator-serving-cert
  ```
- **cert-manager** sees this annotation and knows: “The CA for this webhook config should come from the **Certificate** `opentelemetry-operator-serving-cert` in namespace `hawk-monitor`.”
- cert-manager takes the **CA** (or the cert’s public part, depending on issuer type) from the Secret that was created for that Certificate and **injects it** into the webhook configuration’s `clientConfig.caBundle`.
- The Kubernetes API server uses that **caBundle** to verify the TLS certificate presented by the webhook service when it calls it.

So: the **ClusterIssuer** was used to **create** the cert (and thus the CA); cert-manager then **injects that CA** into the webhook config so the API server trusts the webhook.

### Step 5: Operator uses the Secret for TLS

- The **OpenTelemetry Operator** deployment is configured to load TLS key and certificate from the **Secret** that cert-manager created (e.g. `opentelemetry-operator-controller-manager-service-cert` in hawk-monitor).
- The **webhook** server inside the operator pod serves HTTPS using that key/cert.
- When the API server calls the webhook, it verifies the server cert using the **caBundle** that cert-manager injected. If the cert was issued by the ClusterIssuer and the CA matches, the TLS handshake succeeds.

---

## 3. End-to-end picture

```
┌─────────────────────────────────────────────────────────────────────────────┐
│  You (already have)                                                           │
│  ClusterIssuer "platform-selfsigned"  (cluster-scoped, can issue certs)       │
└─────────────────────────────────────────────────────────────────────────────┘
                                        │
                                        │ referenced by
                                        ▼
┌─────────────────────────────────────────────────────────────────────────────┐
│  Helm creates (when you install the operator in hawk-monitor)                │
│  Certificate "opentelemetry-operator-serving-cert" in namespace hawk-monitor│
│    spec.issuerRef: ClusterIssuer/platform-selfsigned                         │
│    spec.secretName: opentelemetry-operator-controller-manager-service-cert   │
│    spec.dnsNames: [ opentelemetry-operator-webhook.hawk-monitor.svc, ... ]   │
└─────────────────────────────────────────────────────────────────────────────┘
                                        │
                                        │ cert-manager watches Certificate
                                        │ and uses ClusterIssuer to issue
                                        ▼
┌─────────────────────────────────────────────────────────────────────────────┐
│  cert-manager creates                                                        │
│  Secret "opentelemetry-operator-controller-manager-service-cert"             │
│  in namespace hawk-monitor                                                   │
│    Contains: TLS private key + certificate (and CA if applicable)           │
└─────────────────────────────────────────────────────────────────────────────┘
         │                                                    │
         │ mounted/used by                                     │ cert-manager also
         │ operator pod                                        │ injects CA from this
         ▼                                                     │ Certificate into
┌──────────────────────────────┐                               │ webhook configs
│  OpenTelemetry Operator pod  │                               ▼
│  Webhook server (HTTPS)     │               ┌─────────────────────────────────────┐
│  uses this Secret for TLS   │               │  MutatingWebhookConfiguration       │
└──────────────────────────────┘               │  ValidatingWebhookConfiguration    │
         │                                     │  annotation:                        │
         │ TLS handshake                       │   cert-manager.io/inject-ca-from:   │
         │                                     │   hawk-monitor/opentelemetry-...    │
         ▼                                     │  → cert-manager sets caBundle       │
┌──────────────────────────────┐               └─────────────────────────────────────┘
│  Kubernetes API server       │                               │
│  calls webhook, verifies     │◀───────────────────────────────┘
│  server cert using caBundle  │   API server trusts the webhook’s cert
└──────────────────────────────┘
```

---

## 4. Short summary

- **ClusterIssuer** = the “issuer” that cert-manager uses to sign certificates (cluster-wide). It does not create resources by itself; it is **used** when a Certificate requests a cert.
- **Certificate** = created by the **Helm chart** in **hawk-monitor**, with `issuerRef` pointing at your ClusterIssuer. This is the “request” for a cert.
- **cert-manager** = watches the Certificate, uses the ClusterIssuer to **issue** the cert, and writes the key/cert into a **Secret** in hawk-monitor. It also **injects the CA** from that Certificate into the webhook configurations.
- **Operator** = uses the Secret for webhook TLS. **API server** = uses the injected CA to verify the webhook’s server cert.

So: **ClusterIssuer creates the certificate** in the sense that cert-manager **uses the ClusterIssuer to issue** the certificate when it processes the **Certificate** resource that the Helm chart created. You only need the ClusterIssuer to exist; the chart and cert-manager do the rest.
