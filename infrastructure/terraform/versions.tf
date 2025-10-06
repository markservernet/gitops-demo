terraform {
  required_version = ">= 1.8.0"

  required_providers {
    # Example for AWS - adjust based on your cloud provider
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  # State encryption configuration (OpenTofu 1.7+)
  encryption {
    # Key provider using PBKDF2 with passphrase
    key_provider "pbkdf2" "default" {
      # In production, use environment variable or secure secret management
      # passphrase = var.encryption_passphrase
      passphrase = "CHANGE-THIS-TO-SECURE-PASSPHRASE-MIN-16-CHARS"

      # Key derivation iterations (higher = more secure but slower)
      key_length = 32
      iterations = 600000
      salt_length = 32
      hash_function = "sha512"
    }

    # Encryption method configuration
    method "aes_gcm" "state" {
      keys = key_provider.pbkdf2.default
    }

    # Apply encryption to state and plan files
    state {
      method = method.aes_gcm.state

      # Enforce encryption - prevents accidental unencrypted state writes
      enforced = true
    }

    plan {
      method = method.aes_gcm.state

      # Enforce encryption for plan files
      enforced = true
    }
  }
}
