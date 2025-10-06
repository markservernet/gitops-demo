# Remote state backend configuration
# Choose one based on your cloud provider

# =============================================================================
# AWS S3 Backend (with server-side encryption and state locking)
# =============================================================================
terraform {
  backend "s3" {
    bucket = "your-terraform-state-bucket"
    key    = "infrastructure/terraform.tfstate"
    region = "us-east-1"

    # DynamoDB table for state locking
    dynamodb_table = "terraform-state-lock"

    # Server-side encryption with AWS KMS
    encrypt = true
    kms_key_id = "arn:aws:kms:us-east-1:ACCOUNT_ID:key/KEY_ID"

    # Use native S3 locking (OpenTofu 1.8+)
    use_lockfile = true

    # Enable versioning for disaster recovery
    # (Configure this on the S3 bucket itself)

    # OIDC authentication when running in GitHub Actions
    # No access keys needed - uses assume_role via OIDC
    # role_arn = "arn:aws:iam::ACCOUNT_ID:role/GitHubActionsRole"
  }
}

# =============================================================================
# Azure Blob Storage Backend (alternative)
# =============================================================================
# terraform {
#   backend "azurerm" {
#     resource_group_name  = "terraform-state-rg"
#     storage_account_name = "tfstatestorage"
#     container_name       = "tfstate"
#     key                  = "infrastructure.terraform.tfstate"
#
#     # Server-side encryption enabled by default on Azure Storage
#     # Use customer-managed keys for additional security
#     encryption_key = "customer-managed-key"
#
#     # OIDC authentication with Azure Workload Identity
#     use_oidc = true
#     # client_id = "AZURE_CLIENT_ID"
#     # tenant_id = "AZURE_TENANT_ID"
#     # subscription_id = "AZURE_SUBSCRIPTION_ID"
#   }
# }

# =============================================================================
# GCS Backend (Google Cloud Storage - alternative)
# =============================================================================
# terraform {
#   backend "gcs" {
#     bucket = "your-terraform-state-bucket"
#     prefix = "infrastructure"
#
#     # Server-side encryption with customer-managed keys
#     encryption_key = "projects/PROJECT_ID/locations/LOCATION/keyRings/KEYRING/cryptoKeys/KEY"
#
#     # Workload Identity Federation for OIDC
#     # No service account keys needed
#     impersonate_service_account = "github-actions@PROJECT_ID.iam.gserviceaccount.com"
#   }
# }
