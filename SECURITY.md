# Security Guidelines

This document outlines security best practices and guidelines for this GitOps pipeline.

## 🔐 Security Architecture

### Defense in Depth

This implementation uses multiple layers of security:

1. **Authentication Layer**
   - OIDC Workload Identity (no static credentials)
   - GitHub App authentication for Flux
   - Separate plan/apply identities
   - Multi-factor authentication required

2. **Authorization Layer**
   - Least privilege IAM policies
   - RBAC for Kubernetes resources
   - Policy enforcement (Kyverno/OPA)
   - Network policies

3. **Encryption Layer**
   - State encryption (client + server side)
   - Secrets encryption (SOPS)
   - TLS for all connections
   - Encrypted container images

4. **Verification Layer**
   - Image signature verification
   - SBOM generation
   - CVE scanning
   - Policy validation

## 🚨 Critical Security Controls

### 1. Never Commit Secrets

**DO NOT** commit these files:
- `age.key` - SOPS Age private key
- `*.pem`, `*.key` - Private keys
- `.env` - Environment files with secrets
- `terraform.tfvars` - May contain sensitive values
- `kubeconfig` - Contains cluster credentials

**Use instead:**
- GitHub Secrets for CI/CD
- SOPS encrypted files (*.sops.yaml)
- External secret managers (Vault, AWS Secrets Manager)

### 2. State File Security

**Required protections:**
- ✅ Client-side encryption (OpenTofu)
- ✅ Server-side encryption (KMS)
- ✅ State locking enabled
- ✅ Versioning enabled
- ✅ Access logging enabled
- ✅ Restrict access via IAM

**Never:**
- ❌ Commit state files to Git
- ❌ Use local state in production
- ❌ Share state files via email/Slack
- ❌ Use weak encryption passphrases

### 3. OIDC Configuration

**Best practices:**
- ✅ Use repository-specific conditions
- ✅ Separate plan/apply roles
- ✅ Set minimum token TTL
- ✅ Monitor role usage
- ✅ Regular permission audits

**AWS OIDC Example:**
```json
{
  "Condition": {
    "StringEquals": {
      "token.actions.githubusercontent.com:aud": "sts.amazonaws.com"
    },
    "StringLike": {
      "token.actions.githubusercontent.com:sub": "repo:YOUR-ORG/YOUR-REPO:ref:refs/heads/main"
    }
  }
}
```

### 4. SOPS Key Management

**Key rotation schedule:**
- Production KMS keys: Rotate annually
- Age keys: Rotate every 6 months
- Passphrases: Rotate quarterly

**Key storage:**
- Cloud KMS: Managed by cloud provider
- Age keys: Hardware security module (HSM) or secure vault
- Never store keys in:
  - Git repository
  - CI/CD logs
  - Container images
  - Unencrypted storage

### 5. Supply Chain Security

**Image verification:**
```yaml
# Kyverno policy enforces signature verification
verifyImages:
  - imageReferences:
      - "ghcr.io/fluxcd/*"
    attestors:
      - entries:
          - keyless:
              subject: "https://github.com/fluxcd/*"
              issuer: "https://token.actions.githubusercontent.com"
```

**Required checks:**
- ✅ Signed container images (Cosign)
- ✅ SBOM generation
- ✅ CVE scanning (Trivy)
- ✅ Dependency scanning
- ✅ License compliance

### 6. Network Security

**Required controls:**
- ✅ Network policies for all namespaces
- ✅ Egress filtering
- ✅ Private endpoints for state backend
- ✅ TLS 1.2+ only
- ✅ Mutual TLS where applicable

**Example network policy:**
```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: default-deny-all
spec:
  podSelector: {}
  policyTypes:
    - Ingress
    - Egress
```

## 🔍 Security Monitoring

### Required Monitoring

1. **Audit Logging**
   - Enable cloud provider audit logs
   - Kubernetes audit logs
   - GitHub audit log
   - SIEM integration

2. **Alerting**
   - Failed authentication attempts
   - Unauthorized access attempts
   - Policy violations
   - Drift detection
   - Secret access

3. **Metrics**
   - Flux reconciliation failures
   - Policy enforcement violations
   - Image pull errors
   - State access patterns

### Log Retention

- Audit logs: 365 days minimum
- Application logs: 90 days
- Security events: 365 days
- Compliance logs: Per regulatory requirements

## 🛡️ Incident Response

### Security Incident Procedure

1. **Detection**
   - Automated alerts
   - Manual discovery
   - External notification

2. **Containment**
   ```bash
   # Suspend Flux reconciliation
   flux suspend kustomization flux-system

   # Revoke compromised credentials
   # Rotate affected secrets
   # Update SOPS keys
   ```

3. **Investigation**
   - Review audit logs
   - Identify scope of compromise
   - Document timeline
   - Preserve evidence

4. **Remediation**
   - Remove unauthorized access
   - Patch vulnerabilities
   - Update policies
   - Restore from known-good state

5. **Recovery**
   ```bash
   # Resume Flux after verification
   flux resume kustomization flux-system

   # Verify clean state
   flux reconcile kustomization flux-system --with-source
   ```

6. **Post-Incident**
   - Root cause analysis
   - Update runbooks
   - Improve detection
   - Team training

### Emergency Contacts

- Security Team: security@example.com
- On-Call Engineer: oncall@example.com
- Cloud Provider Support: [Support Portal]

## 🔒 Compliance Requirements

### SOC 2 Controls

- Access control (least privilege)
- Encryption at rest and in transit
- Audit logging
- Change management
- Incident response

### GDPR/Privacy

- Data encryption
- Access logging
- Data retention policies
- Right to deletion
- Data processing records

### Industry-Specific

Adjust based on your requirements:
- PCI-DSS
- HIPAA
- FedRAMP
- ISO 27001

## 📋 Security Checklist

### Pre-Production

- [ ] OIDC authentication configured
- [ ] State encryption enabled (client + server)
- [ ] SOPS configured and tested
- [ ] Branch protection enabled
- [ ] Required approvals configured
- [ ] Image signature verification enabled
- [ ] Network policies deployed
- [ ] Audit logging enabled
- [ ] Monitoring configured
- [ ] Incident response plan documented
- [ ] Security scanning in CI/CD
- [ ] Policy enforcement tested

### Regular Audits (Monthly)

- [ ] Review IAM permissions
- [ ] Audit SOPS key usage
- [ ] Review policy violations
- [ ] Check CVE scan results
- [ ] Verify backup integrity
- [ ] Review access logs
- [ ] Update dependencies
- [ ] Test disaster recovery

### Quarterly Reviews

- [ ] Rotate SOPS passphrases
- [ ] Review and update policies
- [ ] Penetration testing
- [ ] Compliance audit
- [ ] Team security training
- [ ] Update runbooks
- [ ] Review incident response plan

### Annual Reviews

- [ ] Rotate KMS keys
- [ ] Full security assessment
- [ ] Update disaster recovery plan
- [ ] Review compliance requirements
- [ ] Third-party security audit

## 🔐 Password/Secret Requirements

### Passphrases

- Minimum length: 16 characters
- Complexity: Mix of upper, lower, numbers, symbols
- No dictionary words
- No personal information
- Use password manager

### API Keys / Tokens

- Minimum entropy: 256 bits
- Auto-generated (no manual creation)
- Single-purpose keys
- Regular rotation
- Immediate revocation when compromised

### Age Keys

```bash
# Generate secure Age key
age-keygen -o age.key

# Secure storage
chmod 600 age.key
# Store in HSM or secure vault
```

## 🚫 Security Anti-Patterns

### DO NOT:

1. **Use static credentials in CI/CD**
   - ❌ AWS access keys in GitHub Secrets
   - ✅ OIDC Workload Identity

2. **Commit secrets to Git**
   - ❌ Plaintext secrets in manifests
   - ✅ SOPS encrypted secrets

3. **Use `:latest` image tags**
   - ❌ `nginx:latest`
   - ✅ `nginx:1.25.3@sha256:...`

4. **Run as root**
   - ❌ `runAsUser: 0`
   - ✅ `runAsNonRoot: true`

5. **Disable security features**
   - ❌ `validationFailureAction: Audit` in production
   - ✅ `validationFailureAction: Enforce`

6. **Skip updates**
   - ❌ Ignoring CVE notifications
   - ✅ Regular dependency updates

## 📞 Security Contacts

### Internal

- Security Team: security@example.com
- DevOps Team: devops@example.com
- Compliance Team: compliance@example.com

### External

- Cloud Provider Security: [Contact Info]
- GitHub Security: https://github.com/security
- CNCF Security: https://github.com/cncf/tag-security

## 📚 Additional Resources

- [CNCF Cloud Native Security Whitepaper](https://www.cncf.io/blog/2020/11/18/announcing-the-cloud-native-security-whitepaper/)
- [CIS Kubernetes Benchmark](https://www.cisecurity.org/benchmark/kubernetes)
- [NIST Cybersecurity Framework](https://www.nist.gov/cyberframework)
- [OWASP Kubernetes Security Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Kubernetes_Security_Cheat_Sheet.html)
- [NSA Kubernetes Hardening Guide](https://media.defense.gov/2022/Aug/29/2003066362/-1/-1/0/CTR_KUBERNETES_HARDENING_GUIDANCE_1.2_20220829.PDF)

## 🔄 Version History

- v1.0.0 (2025-10-05): Initial security guidelines
