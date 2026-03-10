# terraform-istio

Terraform module to deploy **Istio Service Mesh with mTLS** on Amazon EKS, implementing a Zero Trust architecture with triple-layer encryption.

> Companion repository for the blog article: [Istio Service Mesh sur EKS : mTLS et Zero Trust en production](https://lostyzen.github.io/posts/istio-service-mesh-eks/)

## Architecture

```
Client → ALB (ACM/TLS) → IngressGateway (cert-manager) → Pod (SPIFFE/mTLS)
         ─── Segment 1 ───  ─────── Segment 2 ────────  ─── Segment 3 ───
```

**Triple encryption:**

| Segment | From | To | Certificate |
|---------|------|----|-------------|
| 1 | Client | ALB | ACM (or self-signed imported) |
| 2 | ALB | IngressGateway | cert-manager self-signed (ECDSA P-256) |
| 3 | IngressGateway | Pod | Istio CA / SPIFFE (auto-rotated) |

## What gets deployed

- **VPC** with public/private subnets across 3 AZs
- **EKS cluster** (v1.33) with managed node group
- **AWS Load Balancer Controller** (IRSA)
- **Istio** 1.24.2 (base + istiod + IngressGateway)
- **cert-manager** for automated TLS certificate management
- **Application namespace** (`rt-application`) with Istio sidecar injection

## Prerequisites

- Terraform >= 1.5.7
- AWS CLI configured with appropriate credentials
- kubectl

## Quick start

### 1. Deploy infrastructure

```bash
terraform init
terraform plan
terraform apply
```

### 2. Configure kubectl

```bash
aws eks update-kubeconfig --region eu-west-1 --name sandbox-istio-eks
```

### 3. Generate and import self-signed certificate for ALB (sandbox)

In production, use a proper ACM certificate. For sandbox/training:

```bash
# Generate self-signed certificate
openssl req -x509 -nodes -days 365 -newkey ec \
  -pkeyopt ec_paramgen_curve:prime256v1 \
  -keyout tls.key -out tls.crt \
  -subj "/CN=sandbox-istio"

# Import into ACM
aws acm import-certificate \
  --certificate fileb://tls.crt \
  --private-key fileb://tls.key \
  --region eu-west-1

# Note the ARN returned, then update k8s/02-ingress/ingress-alb.yaml
```

### 4. Deploy Kubernetes manifests (in order)

```bash
# cert-manager resources (ClusterIssuer + Certificate)
kubectl apply -f k8s/01-cert-manager/

# ALB Ingress with HTTPS backend
# IMPORTANT: Update the certificate-arn annotation first
kubectl apply -f k8s/02-ingress/

# Istio routing (Gateway + VirtualService)
kubectl apply -f k8s/03-istio-routing/

# Istio security (PeerAuthentication + DestinationRule + AuthorizationPolicy)
kubectl apply -f k8s/04-istio-security/

# Mesh config (Sidecar visibility + Telemetry)
kubectl apply -f k8s/05-istio-mesh-config/

# Demo application
kubectl apply -f k8s/06-demo-app/
```

### 5. Verify

```bash
# Check pods have sidecars (2/2 READY)
kubectl get pods -n rt-application

# Check mTLS status
istioctl x describe pod <POD_NAME> -n rt-application

# Test HTTPS end-to-end (via ALB)
curl -sk https://<ALB_DNS>/

# Prove mTLS is enforced (plaintext rejected)
kubectl exec -n istio-system deploy/istio-ingressgateway -c istio-proxy -- \
  curl -sI http://demo-app.rt-application.svc.cluster.local:80/ 2>&1
# Expected: Connection reset (exit code 56)
```

## Project structure

```
terraform-istio/
├── main.tf                              # VPC, EKS, ALB Controller, Istio, cert-manager
├── variables.tf                         # Input variables
├── outputs.tf                           # Cluster endpoints, namespace info
├── providers.tf                         # AWS, Helm, Kubernetes, kubectl providers
├── versions.tf                          # Terraform and provider versions
├── istio-ingressgateway-manual.yaml     # IngressGateway manifest (K8s 1.33 workaround)
│
└── k8s/
    ├── 00-namespace.yaml                # rt-application namespace (reference)
    ├── 01-cert-manager/
    │   ├── clusterissuer.yaml           # Self-signed ClusterIssuer
    │   └── certificate.yaml             # IngressGateway TLS certificate
    ├── 02-ingress/
    │   └── ingress-alb.yaml             # ALB with backend-protocol: HTTPS
    ├── 03-istio-routing/
    │   ├── gateway.yaml                 # Gateway (HTTPS, hosts: ["*"])
    │   └── virtualservice.yaml          # VirtualService routing
    ├── 04-istio-security/
    │   ├── peerauthentication.yaml      # mTLS STRICT (mesh-wide)
    │   ├── destinationrule.yaml         # ISTIO_MUTUAL
    │   └── authorizationpolicy.yaml     # Zero Trust policies
    ├── 05-istio-mesh-config/
    │   ├── sidecar.yaml                 # Envoy visibility restriction
    │   └── telemetry.yaml               # mTLS metrics enrichment
    └── 06-demo-app/
        ├── deployment.yaml              # Nginx demo app
        └── service.yaml                 # ClusterIP service
```

## Progressive migration

The manifests support a progressive migration strategy:

1. **PERMISSIVE first** — Start with `mode: PERMISSIVE` in PeerAuthentication to allow both mTLS and plaintext
2. **Verify sidecars** — Ensure all pods show `2/2 READY`
3. **Switch to STRICT** — Change to `mode: STRICT` once verified
4. **Rollback if needed** — Instant rollback by patching back to PERMISSIVE (no pod restart)

```bash
# Rollback to PERMISSIVE (instant, no restart)
kubectl patch peerauthentication default -n istio-system \
  --type='merge' -p='{"spec":{"mtls":{"mode":"PERMISSIVE"}}}'
```

## Known issues

### Istio 1.24.2 + Kubernetes 1.33

The Istio Helm `gateway` chart has an incompatibility with K8s 1.33 — the mutating webhook fails to resolve the `auto` image tag. The workaround is a manual IngressGateway deployment (`istio-ingressgateway-manual.yaml`).

### ALB does not send SNI

The AWS ALB does not include SNI in the TLS ClientHello when using `backend-protocol: HTTPS`. The Gateway must use `hosts: ["*"]` to avoid 502 errors.

## Related

- [terraform-quarkus](https://github.com/lostyzen/terraform-quarkus) — Deploy a Quarkus application on this Istio mesh
- [Blog article](https://lostyzen.github.io/posts/istio-service-mesh-eks/) — Full walkthrough and lessons learned

## License

MIT
