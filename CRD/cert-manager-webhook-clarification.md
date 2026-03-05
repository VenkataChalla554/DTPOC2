# Webhook certificate: do you create `opentelemetry-operator-serving-cert`?

**Detailed flow:** For a step-by-step of how the ClusterIssuer is used to create the cert (Certificate → cert-manager → Secret → webhook), see **how-clusterissuer-creates-certificate.md**.

## Short answer

**You do not create it manually.** When you install the OpenTelemetry Operator with Helm (with `admissionWebhooks.certManager.enabled: true`), the **Helm chart creates** a cert-manager **Certificate** resource in the operator namespace (**hawk-monitor**). cert-manager then uses your **ClusterIssuer** to **issue a new TLS certificate** for the webhook. That Certificate resource is what the annotation refers to.

So:
- **Certificate name** (e.g. `opentelemetry-operator-serving-cert`) = created by the **chart** in namespace **hawk-monitor**.
- **ClusterIssuer** = your existing cluster-scoped issuer (e.g. the one you see in hawk-monitor).
- **Result** = a **new** cert dedicated to the webhook, issued by that ClusterIssuer. Your existing certs are unchanged.

---

## What the annotation means

```yaml
cert-manager.io/inject-ca-from: hawk-monitor/opentelemetry-operator-serving-cert
```

- **hawk-monitor** = namespace (operator and webhook).
- **opentelemetry-operator-serving-cert** = name of a cert-manager **Certificate** resource (not a Secret).
- cert-manager uses this to **inject the CA** from that Certificate into the webhook configuration so the Kubernetes API server trusts the webhook’s TLS server cert.

That **Certificate** resource is created by the operator Helm chart at install time. You don’t create it yourself.

---

## Do you use existing ingress/egress certs?

Two approaches:

### 1. Let the chart create a dedicated webhook cert (recommended)

- **What happens:** Helm creates a **Certificate** in **hawk-monitor** that references your **ClusterIssuer**. cert-manager issues a **new** TLS cert (and Secret) **only for the webhook**.
- **Your existing certs:** Other certs are **not** touched. Same ClusterIssuer, new Certificate + new Secret for the operator webhook.
- **You do:** Set `issuerRef.name` in values to your ClusterIssuer name. Install the operator; the chart creates the Certificate and the annotation points to it.

So you use your **existing ClusterIssuer** (e.g. the one you see in hawk-monitor), and the webhook gets its own cert, signed by that issuer.

### 2. Reuse an existing Secret (advanced)

If you already have a **Secret** in `hawk-monitor` that contains a TLS cert valid for the webhook service (e.g. `opentelemetry-operator-webhook.hawk-ingress.svc`), you can:

- Disable cert-manager for the webhook: `admissionWebhooks.certManager.enabled: false`
- Set `admissionWebhooks.autoGenerateCert.enabled: false`
- Set `admissionWebhooks.secretName` to that existing Secret name

Then the chart will not create a Certificate; it will use your Secret. The annotation `cert-manager.io/inject-ca-from` would not be used (you’d be using a pre-created secret, and the chart may not add the CA injection). This is only needed if you have a strict requirement to reuse one specific cert/Secret.

---

## Summary

| Question | Answer |
|----------|--------|
| Do we need to create `opentelemetry-operator-serving-cert`? | **No.** The Helm chart creates the **Certificate** with that name (or similar) when you install the operator. |
| Use existing ClusterIssuer? | You use your **existing ClusterIssuer** (e.g. in hawk-monitor). The chart gets a **new** cert for the webhook from it. Other certs stay as they are; you’re not reusing the same cert file for the webhook unless you do the advanced “reuse existing Secret” setup above. |

So: keep your existing ClusterIssuer; the operator only needs the chart to create its own Certificate and Secret for the webhook in **hawk-monitor**, issued by that ClusterIssuer.
