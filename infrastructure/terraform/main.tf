# Main infrastructure configuration
# This is an example - adjust based on your infrastructure needs

# Variables for encryption and configuration
variable "encryption_passphrase" {
  description = "Passphrase for state encryption (use environment variable)"
  type        = string
  sensitive   = true
  default     = ""
}

variable "environment" {
  description = "Environment name (dev, staging, production)"
  type        = string
  default     = "production"
}

variable "cluster_name" {
  description = "Kubernetes cluster name"
  type        = string
  default     = "gitops-cluster"
}

# Example: EKS Cluster configuration (AWS)
# Uncomment and adjust based on your cloud provider

# module "eks" {
#   source  = "terraform-aws-modules/eks/aws"
#   version = "~> 20.0"
#
#   cluster_name    = var.cluster_name
#   cluster_version = "1.30"
#
#   cluster_endpoint_public_access = true
#
#   # Enable IRSA for Flux and other workloads
#   enable_irsa = true
#
#   vpc_id     = module.vpc.vpc_id
#   subnet_ids = module.vpc.private_subnets
#
#   # Managed node groups
#   eks_managed_node_groups = {
#     default = {
#       min_size     = 2
#       max_size     = 4
#       desired_size = 2
#
#       instance_types = ["t3.medium"]
#
#       # Security best practices
#       iam_role_additional_policies = {
#         AmazonSSMManagedInstanceCore = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
#       }
#     }
#   }
#
#   tags = {
#     Environment = var.environment
#     ManagedBy   = "OpenTofu"
#     GitOps      = "Flux"
#   }
# }

# Example: IAM Role for Flux IRSA (AWS)
# module "flux_irsa" {
#   source  = "terraform-aws-modules/iam/aws//modules/iam-role-for-service-accounts-eks"
#   version = "~> 5.0"
#
#   role_name = "flux-reconciler"
#
#   oidc_providers = {
#     main = {
#       provider_arn               = module.eks.oidc_provider_arn
#       namespace_service_accounts = ["flux-system:source-controller", "flux-system:kustomize-controller"]
#     }
#   }
#
#   role_policy_arns = {
#     policy = aws_iam_policy.flux_ecr_access.arn
#   }
# }

# Outputs
output "cluster_name" {
  description = "Kubernetes cluster name"
  value       = var.cluster_name
}

# output "cluster_endpoint" {
#   description = "Kubernetes cluster endpoint"
#   value       = module.eks.cluster_endpoint
#   sensitive   = true
# }

# output "cluster_certificate_authority_data" {
#   description = "Kubernetes cluster CA certificate"
#   value       = module.eks.cluster_certificate_authority_data
#   sensitive   = true
# }
