# GitOps Pipeline: OpenTofu + Flux + GitHub Actions

Secure GitOps pipeline implementation using OpenTofu, Flux CD, and GitHub Actions with 2025 best practices.

## 🏗️ Architecture Overview

```
┌─────────────────────────────────────────────────────────────┐
│                     GitHub Repository                        │
│  ┌──────────────────┐         ┌─────────────────────────┐  │
│  │ Infrastructure   │         │  Kubernetes Manifests   │  │
│  │  (OpenTofu)      │         │    (Flux Configs)       │  │
│  └────────┬─────────┘         └───────────┬─────────────┘  │
└───────────┼─────────────────────────────────┼───────────────┘
            │                                 │
            │ PR: Plan                        │ Flux Sync
            │ Merge: Apply                    │
            ↓                                 ↓
┌───────────────────────┐         ┌──────────────────────────┐
│   GitHub Actions      │         │   Kubernetes Cluster      │
│                       │         │                           │
│  • Security Scanning  │         │  ┌──────────────────┐    │
│  • Format/Lint/Plan   │────────▶│  │   Flux CD        │    │
│  • OIDC Auth          │         │  │  • GitOps Sync   │    │
│  • Apply (OIDC)       │         │  │  • SOPS Decrypt  │    │
└───────────────────────┘         │  └──────────────────┘    │
                                  │  ┌──────────────────┐    │
                                  │  │ tofu-controller  │    │
                                  │  │  • IaC GitOps    │    │
                                  │  └──────────────────┘    │
                                  │  ┌──────────────────┐    │
                                  │  │   Kyverno        │    │
                                  │  │  • Policies      │    │
                                  │  │  • Enforcement   │    │
                                  │  └──────────────────┘    │
                                  └──────────────────────────┘
```

## 🔐 Security Features

### ✅ State Security
- **Client-side encryption** (OpenTofu 1.7+) with PBKDF2 key derivation
- **Server-side encryption** (S3 SSE-KMS, Azure CMK, GCS CMEK)
- **State locking** with DynamoDB/native S3 locking
- **Versioning enabled** for disaster recovery

### ✅ Authentication
- **OIDC Workload Identity** - No static credentials
  - AWS: IAM OIDC provider with assume role
  - Azure: Workload Identity Federation
  - GCP: Workload Identity Federation
- **GitHub App authentication** for Flux (not PAT)
- **Separate plan/apply identities** (least privilege)

### ✅ Secrets Management
- **SOPS** for GitOps secrets (AWS KMS, Azure KeyVault, GCP KMS, Age)
- **External Secrets Operator** for dynamic secrets
- **CSI Secret Store Driver** for workload secrets
- Automatic decryption at deployment

### ✅ Supply Chain Security
- **Signed container images** (Cosign + OIDC)
- **SBOM generation** (Syft)
- **Image signature verification** (Kyverno)
- **SLSA Build Level 3** provenance

### ✅ Policy Enforcement
- **Kyverno policies**:
  - Verify Flux image signatures
  - Pod Security Standards (restricted)
  - Allowed image registries
  - Required labels and annotations
- **OPA/Gatekeeper** alternative supported

### ✅ CI/CD Security
- **Trivy security scanning** (replaces tfsec)
- **TFLint** for linting
- **Branch protection** with required approvals
- **Approval gates** for production deployments

## 📁 Repository Structure

```
.
├── .github/
│   └── workflows/
│       ├── opentofu-plan.yml      # PR validation pipeline
│       └── opentofu-apply.yml     # Merge automation pipeline
├── infrastructure/
│   ├── terraform/                 # OpenTofu configurations
│   │   ├── main.tf
│   │   ├── versions.tf           # State encryption config
│   │   └── backend.tf            # Remote state backend
│   └── kubernetes/               # Kubernetes manifests
│       └── terraform-example.yaml # tofu-controller resource
├── clusters/
│   └── production/
│       ├── flux-system/          # Flux bootstrap configs
│       │   ├── gotk-sync.yaml
│       │   └── kustomization.yaml
│       └── infrastructure/       # Infrastructure components
│           ├── tofu-controller.yaml
│           ├── kyverno.yaml
│           └── policies/         # Kyverno policies
└── .sops.yaml                    # SOPS encryption rules
```

## 🚀 Getting Started

### Prerequisites

- **OpenTofu CLI** (>= 1.8.0)
- **Flux CLI** (>= 2.0)
- **kubectl** configured for your cluster
- **SOPS** (for secrets encryption)
- **Age or cloud KMS** (for SOPS encryption)
- **GitHub CLI** (gh) - optional

### 1. Configure Cloud Provider Authentication

#### AWS OIDC Setup

```bash
# Create OIDC provider in AWS
aws iam create-open-id-connect-provider \
  --url https://token.actions.githubusercontent.com \
  --client-id-list sts.amazonaws.com \
  --thumbprint-list 6938fd4d98bab03faadb97b34396831e3780aea1

# Create IAM role for GitHub Actions (plan - read-only)
# See: .github/workflows/opentofu-plan.yml for trust policy

# Create IAM role for GitHub Actions (apply - write access)
# See: .github/workflows/opentofu-apply.yml for trust policy
```

#### Azure OIDC Setup

```bash
# Create Azure AD application
az ad app create --display-name "GitHub-Actions-OpenTofu"

# Create federated credential
az ad app federated-credential create \
  --id <APPLICATION_ID> \
  --parameters @federated-credential.json
```

#### GCP Workload Identity Setup

```bash
# Create workload identity pool
gcloud iam workload-identity-pools create github-pool \
  --location=global

# Create workload identity provider
gcloud iam workload-identity-pools providers create-oidc github-provider \
  --location=global \
  --workload-identity-pool=github-pool \
  --issuer-uri=https://token.actions.githubusercontent.com \
  --attribute-mapping="google.subject=assertion.sub,attribute.actor=assertion.actor,attribute.repository=assertion.repository"
```

### 2. Setup Remote State Backend

```bash
# AWS S3 + DynamoDB
aws s3 mb s3://your-terraform-state-bucket
aws s3api put-bucket-versioning \
  --bucket your-terraform-state-bucket \
  --versioning-configuration Status=Enabled

aws dynamodb create-table \
  --table-name terraform-state-lock \
  --attribute-definitions AttributeName=LockID,AttributeType=S \
  --key-schema AttributeName=LockID,KeyType=HASH \
  --billing-mode PAY_PER_REQUEST

# Azure Storage Account
az storage account create \
  --name tfstatestorage \
  --resource-group terraform-state-rg \
  --encryption-services blob

# GCP Storage Bucket
gcloud storage buckets create gs://your-terraform-state-bucket \
  --location=US \
  --uniform-bucket-level-access
```

### 3. Configure SOPS Encryption

#### Using AWS KMS

```bash
# Create KMS key for SOPS
aws kms create-key --description "SOPS encryption key"

# Update .sops.yaml with your KMS key ARN
# See: .sops.yaml
```

#### Using Age (simpler alternative)

```bash
# Generate Age key
age-keygen -o age.key

# Extract public key
grep 'public key:' age.key | cut -d: -f2 | tr -d ' '

# Update .sops.yaml with public key
```

### 4. Setup GitHub Secrets

Configure the following secrets in your GitHub repository:

```bash
# Required secrets
gh secret set AWS_ACCOUNT_ID --body "123456789012"
gh secret set TF_ENCRYPTION_PASSPHRASE --body "your-secure-passphrase-min-16-chars"

# Optional (if using Azure)
gh secret set AZURE_CLIENT_ID --body "your-client-id"
gh secret set AZURE_TENANT_ID --body "your-tenant-id"
gh secret set AZURE_SUBSCRIPTION_ID --body "your-subscription-id"
```

### 5. Bootstrap Flux with GitHub App (Recommended)

```bash
# Install Flux using GitHub App authentication
flux bootstrap github \
  --owner=YOUR-ORG \
  --repository=YOUR-REPO \
  --branch=main \
  --path=clusters/production \
  --personal=false

# Alternative: Using fine-grained PAT
flux bootstrap github \
  --token-auth \
  --owner=YOUR-ORG \
  --repository=YOUR-REPO \
  --branch=main \
  --path=clusters/production \
  --personal
```

### 6. Configure SOPS Decryption for Flux

```bash
# For AWS KMS - use IRSA
kubectl annotate serviceaccount source-controller \
  -n flux-system \
  eks.amazonaws.com/role-arn=arn:aws:iam::ACCOUNT_ID:role/flux-sops-role

# For Age encryption
kubectl create secret generic sops-age \
  --namespace=flux-system \
  --from-file=age.key=./age.key

# Restart source-controller to pick up changes
flux reconcile source git flux-system
```

### 7. Deploy Infrastructure Components

```bash
# Commit and push Flux configurations
git add clusters/
git commit -m "Add Flux infrastructure configuration"
git push

# Verify Flux reconciliation
flux get kustomizations
flux get helmreleases

# Check tofu-controller installation
kubectl get pods -n flux-system | grep tofu-controller

# Verify Kyverno installation
kubectl get pods -n flux-system | grep kyverno
```

## 📝 Usage

### Creating Infrastructure Changes

1. **Create a feature branch**:
   ```bash
   git checkout -b feature/add-new-resource
   ```

2. **Make changes** to `infrastructure/terraform/`

3. **Create Pull Request**:
   - GitHub Actions runs automatically:
     - Security scanning (Trivy)
     - Format/lint/validate
     - `tofu plan` with OIDC auth
     - Plan commented on PR

4. **Review and merge**:
   - After approval, merge to `main`
   - GitHub Actions runs `tofu apply` with OIDC
   - Infrastructure deployed

### Managing Kubernetes Resources via GitOps

1. **Update manifests** in `clusters/production/`

2. **Encrypt secrets** with SOPS:
   ```bash
   sops --encrypt --in-place clusters/production/secret.yaml
   ```

3. **Commit and push**:
   ```bash
   git add clusters/
   git commit -m "Update application config"
   git push
   ```

4. **Flux automatically reconciles** changes

### Using tofu-controller for IaC GitOps

1. **Create Terraform resource**:
   ```yaml
   # See: infrastructure/kubernetes/terraform-example.yaml
   ```

2. **Commit to repository**

3. **tofu-controller** reconciles OpenTofu resources automatically

## 🔍 Monitoring and Troubleshooting

### Check Flux Status

```bash
# Overall status
flux check

# View all resources
flux get all

# View Kustomizations
flux get kustomizations

# View Terraform resources
kubectl get terraform -n flux-system

# View logs
flux logs --level=error
kubectl logs -n flux-system deploy/source-controller
kubectl logs -n flux-system deploy/kustomize-controller
kubectl logs -n flux-system deploy/tofu-controller
```

### Verify Security Policies

```bash
# View Kyverno policies
kubectl get clusterpolicy

# View policy reports
kubectl get polr -A  # Policy Reports
kubectl get cpolr    # Cluster Policy Reports

# Test policy enforcement
kubectl run test --image=nginx:latest  # Should fail (latest tag)
```

### Troubleshoot GitHub Actions

1. Check workflow runs in GitHub UI
2. Verify OIDC role trust relationships
3. Check secrets are configured correctly
4. Review plan/apply logs

## 🔒 Security Best Practices

### 1. State Management
- ✅ Enable client-side encryption (PBKDF2 + KMS)
- ✅ Use strong passphrases (min 16 chars)
- ✅ Enable state versioning
- ✅ Regular state backups
- ✅ Restrict state file access

### 2. Authentication & Authorization
- ✅ Use OIDC (no static credentials)
- ✅ Separate plan/apply roles
- ✅ Least privilege IAM policies
- ✅ Regular credential rotation
- ✅ Multi-factor authentication

### 3. Secrets Management
- ✅ Never commit unencrypted secrets
- ✅ Use SOPS for GitOps secrets
- ✅ External secret managers for dynamic secrets
- ✅ Regular secret rotation
- ✅ Audit secret access

### 4. Supply Chain Security
- ✅ Verify image signatures
- ✅ Use trusted registries only
- ✅ Generate SBOMs
- ✅ Scan for vulnerabilities
- ✅ Pin dependency versions

### 5. Network Security
- ✅ Network policies for all namespaces
- ✅ Egress filtering
- ✅ Private endpoints for state backend
- ✅ TLS for all connections

### 6. Monitoring & Auditing
- ✅ Enable audit logging
- ✅ Monitor for drift
- ✅ Alert on policy violations
- ✅ Regular security scans
- ✅ Compliance checks

## 🔄 Disaster Recovery

### State File Recovery

```bash
# List state versions (S3)
aws s3api list-object-versions \
  --bucket your-terraform-state-bucket \
  --prefix infrastructure/terraform.tfstate

# Restore specific version
aws s3api get-object \
  --bucket your-terraform-state-bucket \
  --key infrastructure/terraform.tfstate \
  --version-id VERSION_ID \
  terraform.tfstate.backup
```

### Flux Recovery

```bash
# Suspend reconciliation
flux suspend kustomization flux-system

# Make fixes
git commit -m "Fix issue"
git push

# Resume reconciliation
flux resume kustomization flux-system
```

## 📚 Additional Resources

- [OpenTofu Documentation](https://opentofu.org/docs/)
- [Flux Documentation](https://fluxcd.io/flux/)
- [tofu-controller Documentation](https://flux-iac.github.io/tofu-controller/)
- [SOPS Documentation](https://github.com/getsops/sops)
- [Kyverno Documentation](https://kyverno.io/)
- [GitHub Actions OIDC](https://docs.github.com/en/actions/deployment/security-hardening-your-deployments/about-security-hardening-with-openid-connect)

## 🤝 Contributing

1. Fork the repository
2. Create a feature branch
3. Make your changes
4. Test thoroughly
5. Submit a pull request

## 📄 License

This project is licensed under the MIT License - see the LICENSE file for details.

## ⚠️ Security Disclosure

If you discover a security vulnerability, please email security@example.com instead of using the issue tracker.
