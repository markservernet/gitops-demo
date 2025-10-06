# Complete Setup Guide - GitOps Pipeline

Step-by-step guide to implement a secure GitOps pipeline with OpenTofu, Flux, and GitHub Actions.

## 📋 Prerequisites Checklist

- [ ] Kubernetes cluster (EKS, AKS, GKE, or self-hosted)
- [ ] GitHub repository with admin access
- [ ] Cloud provider account (AWS, Azure, or GCP)
- [ ] Local tools installed:
  - [ ] OpenTofu CLI >= 1.8.0
  - [ ] Flux CLI >= 2.0
  - [ ] kubectl configured
  - [ ] SOPS
  - [ ] Age (optional, for offline encryption)
  - [ ] GitHub CLI (optional)

## Part 1: Cloud Provider Setup

### Option A: AWS Setup

#### 1.1 Create OIDC Provider for GitHub Actions

```bash
# Create OIDC provider
THUMBPRINT=$(openssl s_client -servername token.actions.githubusercontent.com \
  -showcerts -connect token.actions.githubusercontent.com:443 2>/dev/null | \
  openssl x509 -fingerprint -noout | sed 's/://g' | awk -F= '{print tolower($2)}')

aws iam create-open-id-connect-provider \
  --url https://token.actions.githubusercontent.com \
  --client-id-list sts.amazonaws.com \
  --thumbprint-list 6938fd4d98bab03faadb97b34396831e3780aea1
```

#### 1.2 Create IAM Role for GitHub Actions (Plan - Read Only)

Create `github-actions-plan-trust-policy.json`:
```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Principal": {
        "Federated": "arn:aws:iam::ACCOUNT_ID:oidc-provider/token.actions.githubusercontent.com"
      },
      "Action": "sts:AssumeRoleWithWebIdentity",
      "Condition": {
        "StringEquals": {
          "token.actions.githubusercontent.com:aud": "sts.amazonaws.com"
        },
        "StringLike": {
          "token.actions.githubusercontent.com:sub": "repo:YOUR-ORG/YOUR-REPO:*"
        }
      }
    }
  ]
}
```

```bash
# Create plan role (read-only)
aws iam create-role \
  --role-name GitHubActionsRole-Plan \
  --assume-role-policy-document file://github-actions-plan-trust-policy.json

# Attach read-only policy
aws iam attach-role-policy \
  --role-name GitHubActionsRole-Plan \
  --policy-arn arn:aws:iam::aws:policy/ReadOnlyAccess
```

#### 1.3 Create IAM Role for GitHub Actions (Apply - Write Access)

Create `github-actions-apply-trust-policy.json` (same as plan, different role)

```bash
# Create apply role (write access)
aws iam create-role \
  --role-name GitHubActionsRole-Apply \
  --assume-role-policy-document file://github-actions-apply-trust-policy.json

# Create and attach custom policy with required permissions
cat > apply-policy.json <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": [
        "ec2:*",
        "eks:*",
        "iam:*",
        "s3:*",
        "dynamodb:*"
      ],
      "Resource": "*"
    }
  ]
}
EOF

aws iam create-policy \
  --policy-name GitHubActionsApplyPolicy \
  --policy-document file://apply-policy.json

aws iam attach-role-policy \
  --role-name GitHubActionsRole-Apply \
  --policy-arn arn:aws:iam::ACCOUNT_ID:policy/GitHubActionsApplyPolicy
```

#### 1.4 Setup State Backend (S3 + DynamoDB)

```bash
# Create S3 bucket with versioning
BUCKET_NAME="your-terraform-state-bucket"
REGION="us-east-1"

aws s3 mb s3://${BUCKET_NAME} --region ${REGION}

aws s3api put-bucket-versioning \
  --bucket ${BUCKET_NAME} \
  --versioning-configuration Status=Enabled

# Enable server-side encryption
aws s3api put-bucket-encryption \
  --bucket ${BUCKET_NAME} \
  --server-side-encryption-configuration '{
    "Rules": [{
      "ApplyServerSideEncryptionByDefault": {
        "SSEAlgorithm": "aws:kms",
        "KMSMasterKeyID": "arn:aws:kms:REGION:ACCOUNT_ID:key/KEY_ID"
      }
    }]
  }'

# Block public access
aws s3api put-public-access-block \
  --bucket ${BUCKET_NAME} \
  --public-access-block-configuration \
    "BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true"

# Create DynamoDB table for state locking
aws dynamodb create-table \
  --table-name terraform-state-lock \
  --attribute-definitions AttributeName=LockID,AttributeType=S \
  --key-schema AttributeName=LockID,KeyType=HASH \
  --billing-mode PAY_PER_REQUEST \
  --region ${REGION}
```

#### 1.5 Create KMS Key for SOPS

```bash
# Create KMS key
aws kms create-key \
  --description "SOPS encryption key for Flux secrets" \
  --tags TagKey=Purpose,TagValue=GitOps

# Create alias
aws kms create-alias \
  --alias-name alias/sops-flux \
  --target-key-id <KEY_ID>

# Update .sops.yaml with the key ARN
```

### Option B: Azure Setup

#### 1.1 Create Azure AD Application

```bash
# Create app registration
APP_ID=$(az ad app create \
  --display-name "GitHub-Actions-OpenTofu" \
  --query appId -o tsv)

# Create service principal
az ad sp create --id ${APP_ID}
```

#### 1.2 Configure Workload Identity Federation

Create `federated-credential.json`:
```json
{
  "name": "github-actions",
  "issuer": "https://token.actions.githubusercontent.com",
  "subject": "repo:YOUR-ORG/YOUR-REPO:ref:refs/heads/main",
  "audiences": ["api://AzureADTokenExchange"]
}
```

```bash
# Add federated credential
az ad app federated-credential create \
  --id ${APP_ID} \
  --parameters @federated-credential.json
```

#### 1.3 Setup Storage Account for State

```bash
# Create resource group
az group create --name terraform-state-rg --location eastus

# Create storage account
STORAGE_ACCOUNT="tfstatestorage$(openssl rand -hex 4)"
az storage account create \
  --name ${STORAGE_ACCOUNT} \
  --resource-group terraform-state-rg \
  --location eastus \
  --sku Standard_LRS \
  --encryption-services blob \
  --min-tls-version TLS1_2

# Create container
az storage container create \
  --name tfstate \
  --account-name ${STORAGE_ACCOUNT}
```

#### 1.4 Create Azure Key Vault for SOPS

```bash
# Create Key Vault
az keyvault create \
  --name "your-keyvault" \
  --resource-group terraform-state-rg \
  --location eastus

# Create encryption key
az keyvault key create \
  --vault-name "your-keyvault" \
  --name "sops-key" \
  --protection software
```

### Option C: GCP Setup

#### 1.1 Create Workload Identity Pool

```bash
# Set project
PROJECT_ID="your-project-id"
gcloud config set project ${PROJECT_ID}

# Create workload identity pool
gcloud iam workload-identity-pools create github-pool \
  --location=global \
  --description="Pool for GitHub Actions"

# Create provider
gcloud iam workload-identity-pools providers create-oidc github-provider \
  --location=global \
  --workload-identity-pool=github-pool \
  --issuer-uri=https://token.actions.githubusercontent.com \
  --attribute-mapping="google.subject=assertion.sub,attribute.actor=assertion.actor,attribute.repository=assertion.repository" \
  --attribute-condition="assertion.repository=='YOUR-ORG/YOUR-REPO'"
```

#### 1.2 Create Service Account

```bash
# Create service account
gcloud iam service-accounts create github-actions-opentofu \
  --display-name="GitHub Actions OpenTofu"

# Grant permissions
gcloud projects add-iam-policy-binding ${PROJECT_ID} \
  --member="serviceAccount:github-actions-opentofu@${PROJECT_ID}.iam.gserviceaccount.com" \
  --role="roles/editor"

# Allow workload identity
gcloud iam service-accounts add-iam-policy-binding \
  "github-actions-opentofu@${PROJECT_ID}.iam.gserviceaccount.com" \
  --role="roles/iam.workloadIdentityUser" \
  --member="principalSet://iam.googleapis.com/projects/PROJECT_NUMBER/locations/global/workloadIdentityPools/github-pool/attribute.repository/YOUR-ORG/YOUR-REPO"
```

#### 1.3 Setup GCS for State

```bash
# Create bucket
gcloud storage buckets create gs://your-terraform-state-bucket \
  --location=US \
  --uniform-bucket-level-access

# Enable versioning
gcloud storage buckets update gs://your-terraform-state-bucket \
  --versioning
```

#### 1.4 Create KMS Key for SOPS

```bash
# Create key ring
gcloud kms keyrings create sops \
  --location global

# Create key
gcloud kms keys create sops-key \
  --location global \
  --keyring sops \
  --purpose encryption
```

## Part 2: SOPS Configuration

### Option 1: Using Cloud KMS (Recommended)

Already created above. Update `.sops.yaml` with your key:

**AWS:**
```yaml
kms: 'arn:aws:kms:us-east-1:ACCOUNT_ID:key/KEY_ID'
```

**Azure:**
```yaml
azure_keyvault: 'https://your-keyvault.vault.azure.net/keys/sops-key/version'
```

**GCP:**
```yaml
gcp_kms: 'projects/PROJECT_ID/locations/global/keyRings/sops/cryptoKeys/sops-key'
```

### Option 2: Using Age (Offline/Local)

```bash
# Generate Age key
age-keygen -o age.key

# Output will show:
# Public key: age1xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx

# Update .sops.yaml with public key
# Keep age.key SECURE - this is your private key!
```

## Part 3: GitHub Configuration

### 3.1 Configure GitHub Secrets

```bash
# Set required secrets
gh secret set AWS_ACCOUNT_ID --body "123456789012"
gh secret set TF_ENCRYPTION_PASSPHRASE --body "$(openssl rand -base64 32)"

# For Azure
gh secret set AZURE_CLIENT_ID --body "${APP_ID}"
gh secret set AZURE_TENANT_ID --body "$(az account show --query tenantId -o tsv)"
gh secret set AZURE_SUBSCRIPTION_ID --body "$(az account show --query id -o tsv)"

# For GCP
gh secret set GCP_PROJECT_ID --body "${PROJECT_ID}"
gh secret set GCP_WORKLOAD_IDENTITY_PROVIDER --body "projects/PROJECT_NUMBER/locations/global/workloadIdentityPools/github-pool/providers/github-provider"
```

### 3.2 Configure Branch Protection

```bash
# Using GitHub CLI
gh api repos/YOUR-ORG/YOUR-REPO/branches/main/protection \
  --method PUT \
  --field required_status_checks='{"strict":true,"contexts":["validate","security-scan","plan"]}' \
  --field enforce_admins=true \
  --field required_pull_request_reviews='{"required_approving_review_count":1}' \
  --field restrictions=null
```

Or via GitHub UI:
1. Settings → Branches → Add rule
2. Branch name: `main`
3. ✅ Require pull request before merging
4. ✅ Require approvals: 1
5. ✅ Require status checks: `validate`, `security-scan`, `plan`
6. ✅ Require branches to be up to date
7. ✅ Include administrators

## Part 4: Kubernetes Cluster Setup

### 4.1 Create Kubernetes Cluster (if needed)

**AWS EKS:**
```bash
eksctl create cluster \
  --name gitops-cluster \
  --region us-east-1 \
  --nodegroup-name standard-workers \
  --node-type t3.medium \
  --nodes 2 \
  --nodes-min 1 \
  --nodes-max 4 \
  --managed \
  --enable-ssm
```

**Azure AKS:**
```bash
az aks create \
  --resource-group gitops-rg \
  --name gitops-cluster \
  --node-count 2 \
  --enable-managed-identity \
  --generate-ssh-keys
```

**GCP GKE:**
```bash
gcloud container clusters create gitops-cluster \
  --zone us-central1-a \
  --num-nodes 2 \
  --machine-type e2-medium \
  --enable-autoscaling \
  --min-nodes 1 \
  --max-nodes 4 \
  --workload-pool=${PROJECT_ID}.svc.id.goog
```

### 4.2 Configure kubectl

```bash
# AWS
aws eks update-kubeconfig --name gitops-cluster --region us-east-1

# Azure
az aks get-credentials --resource-group gitops-rg --name gitops-cluster

# GCP
gcloud container clusters get-credentials gitops-cluster --zone us-central1-a
```

## Part 5: Flux Installation

### 5.1 Pre-flight Check

```bash
flux check --pre
```

### 5.2 Bootstrap Flux (GitHub App - Recommended)

```bash
# Bootstrap with GitHub App (creates app automatically)
flux bootstrap github \
  --owner=YOUR-ORG \
  --repository=YOUR-REPO \
  --branch=main \
  --path=clusters/production \
  --personal=false \
  --components-extra=image-reflector-controller,image-automation-controller
```

Follow prompts to create GitHub App.

### 5.3 Alternative: Bootstrap with PAT

```bash
# Export GitHub token
export GITHUB_TOKEN=<your-token>

# Bootstrap
flux bootstrap github \
  --token-auth \
  --owner=YOUR-ORG \
  --repository=YOUR-REPO \
  --branch=main \
  --path=clusters/production \
  --personal
```

### 5.4 Configure SOPS Decryption

**For AWS KMS (using IRSA):**

```bash
# Create IAM role for Flux
cat > flux-sops-trust-policy.json <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Principal": {
        "Federated": "arn:aws:iam::ACCOUNT_ID:oidc-provider/oidc.eks.REGION.amazonaws.com/id/CLUSTER_ID"
      },
      "Action": "sts:AssumeRoleWithWebIdentity"
    }
  ]
}
EOF

aws iam create-role \
  --role-name flux-sops-role \
  --assume-role-policy-document file://flux-sops-trust-policy.json

# Attach KMS permissions
cat > flux-sops-policy.json <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": ["kms:Decrypt", "kms:DescribeKey"],
      "Resource": "arn:aws:kms:REGION:ACCOUNT_ID:key/KEY_ID"
    }
  ]
}
EOF

aws iam put-role-policy \
  --role-name flux-sops-role \
  --policy-name sops-decrypt \
  --policy-document file://flux-sops-policy.json

# Annotate service accounts
kubectl annotate serviceaccount source-controller \
  -n flux-system \
  eks.amazonaws.com/role-arn=arn:aws:iam::ACCOUNT_ID:role/flux-sops-role

kubectl annotate serviceaccount kustomize-controller \
  -n flux-system \
  eks.amazonaws.com/role-arn=arn:aws:iam::ACCOUNT_ID:role/flux-sops-role
```

**For Age encryption:**

```bash
# Create secret with Age key
kubectl create secret generic sops-age \
  --namespace=flux-system \
  --from-file=age.key=./age.key
```

### 5.5 Restart Controllers

```bash
flux reconcile source git flux-system
kubectl rollout restart deployment -n flux-system source-controller
kubectl rollout restart deployment -n flux-system kustomize-controller
```

## Part 6: Verify Installation

### 6.1 Check Flux Components

```bash
flux check
flux get sources git
flux get kustomizations
```

### 6.2 Check Infrastructure Components

```bash
# Wait for tofu-controller
kubectl wait --for=condition=ready helmrelease/tofu-controller \
  -n flux-system --timeout=5m

# Wait for Kyverno
kubectl wait --for=condition=ready helmrelease/kyverno \
  -n flux-system --timeout=5m

# Check pods
kubectl get pods -n flux-system
```

### 6.3 Verify SOPS Decryption

```bash
# Create test secret
cat > test-secret.yaml <<EOF
apiVersion: v1
kind: Secret
metadata:
  name: test-secret
  namespace: default
stringData:
  password: super-secret-value
EOF

# Encrypt with SOPS
sops --encrypt --in-place test-secret.yaml

# Commit and verify Flux can decrypt
git add test-secret.yaml
git commit -m "Test SOPS decryption"
git push

# Check if secret was created
kubectl get secret test-secret -n default
```

## Part 7: First Infrastructure Deployment

### 7.1 Update Backend Configuration

Edit `infrastructure/terraform/backend.tf` with your actual values.

### 7.2 Update Main Configuration

Edit `infrastructure/terraform/main.tf` with your infrastructure code.

### 7.3 Create Pull Request

```bash
git checkout -b feature/initial-infrastructure
git add infrastructure/
git commit -m "Add initial infrastructure configuration"
git push origin feature/initial-infrastructure

# Create PR
gh pr create --title "Initial infrastructure" --body "Deploy initial infrastructure"
```

### 7.4 Review Plan

- GitHub Actions will run `tofu plan`
- Review the plan in PR comments
- Verify security scans pass

### 7.5 Merge and Deploy

```bash
# Merge PR
gh pr merge --auto --squash

# Monitor deployment
flux logs --follow
```

## Part 8: Post-Deployment Validation

### 8.1 Verify State Files

```bash
# AWS S3
aws s3 ls s3://your-terraform-state-bucket/

# Check encryption
aws s3api head-object \
  --bucket your-terraform-state-bucket \
  --key infrastructure/terraform.tfstate
```

### 8.2 Verify Policy Enforcement

```bash
# Test image signature verification
kubectl run test --image=nginx:latest
# Should be blocked by Kyverno

# View policy reports
kubectl get polr -A
```

### 8.3 Setup Monitoring (Optional)

```bash
# Install Prometheus + Grafana for monitoring
# Enable Flux and Kyverno metrics
```

## 🎉 Congratulations!

Your GitOps pipeline is now fully configured with:
- ✅ OpenTofu with encrypted state
- ✅ Flux CD with SOPS decryption
- ✅ GitHub Actions with OIDC authentication
- ✅ tofu-controller for IaC GitOps
- ✅ Kyverno for policy enforcement
- ✅ Security scanning and compliance

## 📚 Next Steps

1. Add more infrastructure resources
2. Configure notifications (Slack, Teams)
3. Set up monitoring dashboards
4. Implement backup strategies
5. Document runbooks
6. Train team members

## 🆘 Troubleshooting

See [README.md](README.md#-monitoring-and-troubleshooting) for troubleshooting guide.
