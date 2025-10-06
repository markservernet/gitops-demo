# Production-Grade Secure NATS Super-Cluster Setup

**Version:** 2025 Production Standards
**Compliance:** HIPAA, PCI DSS, GDPR, ISO 27001

This document provides comprehensive guidance for deploying a production-grade, secure NATS super-cluster with Role-Based Access Control (RBAC) and compliance best practices.

---

## Table of Contents

1. [Architecture Overview](#architecture-overview)
2. [Super-Cluster Configuration](#super-cluster-configuration)
3. [JetStream Cluster Setup](#jetstream-cluster-setup)
4. [Security & Authentication](#security--authentication)
5. [Authorization & RBAC](#authorization--rbac)
6. [TLS Configuration](#tls-configuration)
7. [Encryption at Rest](#encryption-at-rest)
8. [Compliance Considerations](#compliance-considerations)
9. [High Availability & Disaster Recovery](#high-availability--disaster-recovery)
10. [Monitoring & Observability](#monitoring--observability)
11. [Network Security](#network-security)
12. [Kubernetes Deployment](#kubernetes-deployment)

---

## Architecture Overview

### Super-Cluster Topology

A NATS super-cluster connects multiple regional clusters into a full mesh using **Gateways**, enabling:

- **Global message routing** with geo-location affinity
- **Disaster recovery** across regions/cloud providers
- **Optimized interest propagation** reducing connection overhead
- **Queue distribution** across geographic boundaries

**Key Characteristics:**
- Each cluster node connects to a single node in every remote cluster
- Outbound connections: `Ni(M-1)` where Ni = nodes in gateway i, M = total gateways
- Significantly reduces connection complexity vs full mesh clustering

---

## Super-Cluster Configuration

### Gateway Setup

All servers in a cluster must have gateway configuration with the **same cluster name**.

**Example Configuration:**

```conf
# Server in US-East Cluster
server_name: "us-east-1"
listen: 0.0.0.0:4222

cluster {
  name: "us-east"
  listen: 0.0.0.0:6222
  routes: [
    nats://us-east-1:6222
    nats://us-east-2:6222
    nats://us-east-3:6222
  ]
}

gateway {
  name: "us-east"
  listen: 0.0.0.0:7222

  gateways: [
    {
      name: "us-west"
      urls: [
        nats://us-west-1:7222
        nats://us-west-2:7222
      ]
    },
    {
      name: "eu-central"
      urls: [
        nats://eu-central-1:7222
        nats://eu-central-2:7222
      ]
    }
  ]
}
```

### Best Practices

- **List all seed servers** in the gateways section for discovery
- **Ensure bidirectional connectivity** between all gateway nodes
- **Use dedicated gateway port** (default: 7222, different from clustering port 6222)
- **Configure interest-only mode** to optimize traffic (messages sent only for subjects with explicit interest)

---

## JetStream Cluster Setup

### Production Requirements

**Cluster Size:** Deploy **3 or 5 servers** for optimal fault tolerance
- 3-node cluster: tolerates 1 node failure
- 5-node cluster: tolerates 2 node failures

**Resource Recommendations:**
- **CPU:** Minimum 4 cores per node
- **Memory:** Minimum 8 GiB per node
  - Configure `GOMEMLIMIT=6GiB` (80-90% of total memory)
- **Storage:** Fast SSD (local, NOT NAS/NFS)
  - JetStream replicates data; local SSD provides best performance

### Raft Consensus Configuration

JetStream uses **RAFT** consensus with three distinct groups:

1. **Meta Group** - All servers join; manages JetStream API
2. **Stream Group** - Per-stream RAFT group synchronizing state/data
3. **Consumer Group** - Per-consumer RAFT group synchronizing consumer state

**Quorum:** Majority required (`cluster_size/2 + 1`)
- 3-node cluster: 2 nodes for quorum
- 5-node cluster: 3 nodes for quorum

### Example Configuration

**Node 1:**
```conf
server_name: "js-node-1"
listen: 0.0.0.0:4222

jetstream {
  store_dir: "/var/lib/nats/jetstream"
  max_mem: 6G
  max_file: 100G
}

cluster {
  name: "js-cluster"
  listen: 0.0.0.0:6222
  routes: [
    nats://js-node-1:6222
    nats://js-node-2:6222
    nats://js-node-3:6222
  ]
}
```

**Node 2 & 3:** Similar configuration with unique `server_name` values.

### Multi-Zone Distribution

For **5-node clusters**, distribute across **3 availability zones**:
- Zone 1: 2 servers
- Zone 2: 2 servers
- Zone 3: 1 server

This ensures survivability of complete zone failures.

---

## Security & Authentication

### Recommended: Decentralized JWT Authentication

**JWT authentication** is the **recommended production approach** for 2025:

✅ **Advantages:**
- No private information stored in server memory
- Decentralized user/account management without server restarts
- Cryptographic chain of trust (Operator → Account → User)
- Supports self-service models for teams

**Authentication Hierarchy:**
```
Operator (Root of Trust)
  └── Account (Isolation Context)
      └── User (Individual Credentials)
```

### Setup with nsc Tool

**1. Install nsc:**
```bash
curl -sSL https://nats-io.github.io/nsc/install.sh | sh
```

**2. Create Operator:**
```bash
nsc add operator --name production-operator
```

**3. Create System Account:**
```bash
nsc add account --name SYS
nsc edit operator --system-account SYS
```

**4. Create Application Accounts:**
```bash
nsc add account --name payments-service
nsc add account --name user-service
nsc add account --name analytics-service
```

**5. Create Users:**
```bash
nsc add user --account payments-service --name payment-processor
nsc add user --account user-service --name api-gateway
```

**6. Generate User Credentials:**
```bash
nsc generate creds --account payments-service --name payment-processor > payment-processor.creds
```

### Server Configuration with JWT

**Using NATS-Based Resolver (Recommended for Production):**

```conf
server_name: "nats-prod-1"
listen: 0.0.0.0:4222

# System account for internal communication
system_account: SYS

# Operator JWT
operator: /etc/nats/creds/operator.jwt

resolver {
  type: full
  dir: "/var/lib/nats/jwt"
  allow_delete: false
  interval: "2m"
  limit: 1000
}
```

**Push updated account JWTs to server:**
```bash
nsc push --account payments-service --system-account SYS
```

### Alternative: Auth Callout for Custom IAM

For integration with **LDAP, SAML, OAuth, or custom IAM systems**, use **Auth Callout**:

```conf
authorization {
  auth_callout {
    # Custom authentication service
    issuer: "$SYS.REQ.USER.AUTH"
    # Account running the auth service
    account: AUTH_SERVICE
  }
}
```

This delegates authentication to a custom NATS service that can integrate with your existing identity provider.

---

## Authorization & RBAC

### Subject-Level Permissions

NATS provides **granular subject-level authorization** resembling RBAC.

**Permission Model:**
- **Publish permissions:** Control which subjects a user can publish to
- **Subscribe permissions:** Control which subjects a user can subscribe to
- **Queue permissions:** Control queue group access
- **Response permissions:** Temporary publish permissions for request-reply

### Configuration Examples

**Basic Permissions:**
```conf
authorization {
  users = [
    {
      user: admin
      password: $2a$11$... # bcrypt hash
      permissions: {
        publish: ">"      # Publish to all subjects
        subscribe: ">"    # Subscribe to all subjects
      }
    },
    {
      user: payment-service
      password: $2a$11$...
      permissions: {
        publish: ["payments.process", "payments.refund"]
        subscribe: ["payments.requests.>", "_INBOX.>"]
        allow_responses: {
          max: 100
          expires: "1m"
        }
      }
    },
    {
      user: analytics-reader
      password: $2a$11$...
      permissions: {
        publish: {
          deny: ">"  # Cannot publish anywhere
        }
        subscribe: ["analytics.>", "metrics.>"]
      }
    }
  ]
}
```

### JWT-Based Authorization

When using JWT authentication, permissions are embedded in user JWTs:

```bash
# Create user with specific permissions
nsc add user --account payments-service --name payment-api \
  --allow-pub "payments.>" \
  --allow-sub "requests.payments.>" \
  --allow-sub "_INBOX.>" \
  --response-ttl 1m \
  --response-max 100
```

### Account Isolation

**Each account has isolated subject namespace:**
- Message published to `payments.process` in Account A is NOT visible to Account B subscribers
- Provides multi-tenancy isolation
- Accounts can explicitly export/import subjects for controlled cross-account communication

**Example: Exporting Services Between Accounts**

```bash
# Account A exports a service
nsc add export --account service-provider --subject "api.user.lookup" --service

# Account B imports the service
nsc add import --account service-consumer --src-account service-provider --service --subject "api.user.lookup"
```

---

## TLS Configuration

### Production Requirements

⚠️ **CRITICAL:** Self-signed certificates should **NOT** be used in production.

**Requirements:**
- Use certificates from a **trusted Certificate Authority** (public or internal CA)
- Minimum TLS version: **1.2** (default)
- Certificate Extended Key Usage:
  - Server: "TLS WWW server authentication"
  - Client: "TLS WWW client authentication" (for mutual TLS)

### Server TLS Configuration

```conf
tls {
  cert_file: "/etc/nats/certs/server-cert.pem"
  key_file: "/etc/nats/certs/server-key.pem"
  ca_file: "/etc/nats/certs/ca-cert.pem"

  # Require client certificate verification
  verify: true

  # TLS settings
  min_version: "1.2"
  timeout: 2

  # TLS-first handshake (NATS v2.10.4+)
  handshake_first: true
}
```

### Cluster TLS (Mutual TLS Required)

**TLS mutual authentication is the ONLY way to secure cluster routes:**

```conf
cluster {
  name: "production-cluster"
  listen: 0.0.0.0:6222

  tls {
    cert_file: "/etc/nats/certs/cluster-cert.pem"
    key_file: "/etc/nats/certs/cluster-key.pem"
    ca_file: "/etc/nats/certs/ca-cert.pem"
    verify: true
  }

  routes: [
    nats://node-1:6222
    nats://node-2:6222
    nats://node-3:6222
  ]
}
```

### Gateway TLS

```conf
gateway {
  name: "us-east"
  listen: 0.0.0.0:7222

  tls {
    cert_file: "/etc/nats/certs/gateway-cert.pem"
    key_file: "/etc/nats/certs/gateway-key.pem"
    ca_file: "/etc/nats/certs/ca-cert.pem"
    verify: true
    timeout: 2
  }

  gateways: [...]
}
```

### Certificate Rotation Best Practices

1. **Automate certificate renewal** (e.g., with cert-manager on Kubernetes)
2. **Monitor certificate expiration** (alerting at 30/7 days before expiry)
3. **Use certificate pinning** for additional security
4. **Store private keys securely** (use secrets management tools)
5. **Implement zero-downtime rotation** (deploy new certs, then reload NATS)

```bash
# Reload server configuration without restart
nats-server --signal reload
```

---

## Encryption at Rest

**Supported since NATS Server v2.3.0**

Encrypts:
- Message blocks (headers & payloads)
- Stream metadata files
- Consumer metadata files

### Supported Ciphers

1. **ChaCha20-Poly1305** (recommended) - AEAD cipher
2. **AES-GCM** - AES Galois/Counter Mode

### Configuration

```conf
jetstream {
  store_dir: "/var/lib/nats/jetstream"

  # Encryption at rest
  cipher: "chachapoly"  # or "aes"
  key: "base64-encoded-32-byte-key"
}
```

### Best Practices

**1. Use Environment Variables for Keys:**

```bash
# Generate secure key
openssl rand -base64 32

# Start NATS with key from environment
export JS_KEY="your-generated-key-here"
nats-server -c /etc/nats/nats.conf
```

```conf
jetstream {
  cipher: "chachapoly"
  key: $JS_KEY  # Reference environment variable
}
```

**2. Key Management:**
- **Store keys in secure vaults** (HashiCorp Vault, AWS Secrets Manager, Azure Key Vault)
- **Implement key rotation policies** (recommend annual rotation minimum)
- **Backup keys separately** from data backups
- **Use different keys per environment** (dev/staging/production)

**3. Performance Considerations:**
- Encryption overhead: 1-30% performance decrease (hardware-dependent)
- Use modern CPUs with AES-NI or hardware acceleration
- Prefer filesystem encryption when available (defense in depth)

**4. Important Notes:**
- ⚠️ **Existing unencrypted data remains unencrypted** after enabling encryption
- To encrypt existing data: create new encrypted stream, mirror old stream, migrate
- Backup encryption keys securely; **data is irrecoverable without keys**

---

## Compliance Considerations

### General Compliance Framework

While NATS itself does not have specific HIPAA/PCI DSS/GDPR certifications, it provides the **security building blocks** for compliance:

✅ **Data Classification**
✅ **Encryption in Transit** (TLS)
✅ **Encryption at Rest** (ChaCha20-Poly1305/AES-GCM)
✅ **Access Controls** (Subject-level permissions)
✅ **Audit Logging** (Authentication/authorization events)
✅ **Multi-tenancy Isolation** (Account namespaces)

### HIPAA Compliance

**Protected Health Information (PHI) Requirements:**

1. **Access Controls:**
   - Use JWT authentication with unique user credentials
   - Implement subject-level permissions restricting PHI access
   - Enable account isolation for different applications/departments

2. **Audit Logging:**
   - Enable audit logging: `nats events` for API access audit trail
   - Log all authentication attempts
   - Monitor access patterns for anomalies

3. **Encryption:**
   - **In transit:** TLS 1.2+ with mutual authentication
   - **At rest:** ChaCha20-Poly1305 or AES-GCM encryption
   - Secure key management (vault storage)

4. **Data Retention:**
   - Configure JetStream retention policies per compliance requirements
   - Implement automated purging of expired messages

```bash
# Create stream with retention policy
nats stream add phi-data \
  --subjects "phi.>" \
  --retention limits \
  --max-age 7y \
  --storage file \
  --replicas 3
```

### PCI DSS Compliance

**Cardholder Data Environment (CDE) Requirements:**

1. **Network Segmentation:**
   - Deploy NATS in dedicated network segments
   - Use accounts to isolate payment processing traffic
   - Implement strict subject-level permissions

2. **Encryption:**
   - **Requirement 4:** Encrypt transmission with TLS 1.2+
   - **Requirement 3:** Encrypt stored cardholder data (at-rest encryption)

3. **Access Control:**
   - **Requirement 7:** Restrict access to cardholder data by business need-to-know
   - Use JWT authentication with role-based permissions
   - Implement least privilege principle

4. **Monitoring:**
   - **Requirement 10:** Track and monitor all access to cardholder data
   - Enable NATS audit logging
   - Integrate with SIEM (Splunk, ELK, etc.)

5. **Logging Requirements:**
   - User identification
   - Type of event
   - Date and time
   - Success/failure indication
   - Origination of event
   - Identity/name of affected data/system

### GDPR Compliance

**Personal Data Protection:**

1. **Data Minimization:**
   - Only transmit necessary personal data
   - Use JetStream retention policies to enforce data minimization
   - Implement automated deletion

2. **Right to Erasure:**
   - Implement message purging capabilities
   - Use stream sequences for targeted deletion

```bash
# Delete specific message range
nats stream purge my-stream --seq 1000-2000
```

3. **Data Portability:**
   - Enable data export capabilities
   - Use NATS stream backup for data export requests

4. **Encryption & Pseudonymization:**
   - Encrypt all personal data in transit (TLS)
   - Encrypt all personal data at rest (JetStream encryption)
   - Consider pseudonymization of identifiers in message subjects

5. **Data Processing Records:**
   - Enable comprehensive audit logging
   - Track all access to personal data
   - Maintain records of processing activities

6. **Cross-Border Transfers:**
   - Use gateway configurations to control data locality
   - Deploy regional super-clusters per data sovereignty requirements
   - Configure stream placement policies

```bash
# Create stream with placement in specific cluster
nats stream add eu-user-data \
  --subjects "users.eu.>" \
  --placement "eu-cluster" \
  --replicas 3
```

### ISO 27001 Alignment

**Information Security Management:**

1. **A.9 Access Control:**
   - JWT authentication with NKeys
   - Subject-level authorization
   - Multi-factor authentication (via Auth Callout to IdP)

2. **A.10 Cryptography:**
   - TLS 1.2+ for transit
   - ChaCha20-Poly1305/AES-GCM for rest
   - Secure key management practices

3. **A.12 Operations Security:**
   - Change management (NATS config version control)
   - Capacity management (monitoring & alerting)
   - Logging and monitoring

4. **A.14 System Acquisition:**
   - Security testing before production
   - Secure development lifecycle for NATS integrations

### Compliance Checklist

- [ ] **Encryption in transit enabled** (TLS 1.2+)
- [ ] **Encryption at rest enabled** (ChaCha20-Poly1305/AES-GCM)
- [ ] **Authentication configured** (JWT preferred)
- [ ] **Authorization configured** (subject-level permissions)
- [ ] **Audit logging enabled** (nats events, server logs)
- [ ] **Log retention policy defined** (per regulatory requirements)
- [ ] **Key management procedures documented**
- [ ] **Access control policies documented**
- [ ] **Data retention policies configured**
- [ ] **Disaster recovery plan tested**
- [ ] **Security monitoring implemented** (SIEM integration)
- [ ] **Regular security audits scheduled**
- [ ] **Incident response plan documented**
- [ ] **Data classification scheme implemented**
- [ ] **Network segmentation deployed**

---

## High Availability & Disaster Recovery

### High Availability Strategy

**1. JetStream Replication**

Configure streams with **R3 or R5 replication**:

```bash
# Create stream with 3 replicas
nats stream add critical-data \
  --subjects "critical.>" \
  --storage file \
  --replicas 3 \
  --retention limits \
  --discard old
```

**Automatic Replacement:**
- NATS automatically creates replacement stream replicas when nodes fail
- Requires minimum RAFT quorum: `floor(R/2) + 1`
- R3 stream can tolerate 1 node failure
- R5 stream can tolerate 2 node failures

⚠️ **WARNING:** R1 streams (single replica) have NO automatic recovery. If the node fails, **recovery from backup is required**.

**2. Stream Mirroring for DR**

Mirror critical streams across geographic regions:

```bash
# Create mirror in DR region
nats stream add critical-data-mirror \
  --mirror critical-data \
  --placement "eu-cluster"
```

**Benefits:**
- Cross-region redundancy
- Disaster recovery capability
- Read-only replicas for analytics

**3. Gateway-Based Multi-Region**

Deploy super-cluster across regions:
- **Primary Region:** US-East (3 nodes)
- **Secondary Region:** US-West (3 nodes)
- **DR Region:** EU-Central (3 nodes)

Configure gateways to connect all regions with automatic failover.

### Disaster Recovery Procedures

**Backup Strategy:**

```bash
# Backup single stream
nats stream backup critical-data --data > critical-data-backup.tar.gz

# Backup entire account
nats account backup payments-account > account-backup.tar.gz
```

**Backup Schedule Recommendations:**
- **Critical streams:** Every 4 hours
- **Standard streams:** Daily
- **Test backups:** Weekly restore tests
- **Retention:** 30 days minimum, 7 years for compliance data

**Restore Procedure:**

```bash
# Restore stream
nats stream restore critical-data < critical-data-backup.tar.gz
```

**Recovery Time Objective (RTO) / Recovery Point Objective (RPO):**

| Tier | Configuration | RTO | RPO |
|------|---------------|-----|-----|
| Critical | R5 + Cross-region mirror | < 1 min | 0 (sync replication) |
| High | R3 + Daily backups | < 5 min | < 24 hours |
| Standard | R3 + Weekly backups | < 15 min | < 7 days |

### Failure Scenarios

**1. Single Node Failure:**
- **Impact:** None (with R3+ replication)
- **Action:** Investigate and replace failed node
- **Recovery:** Automatic

**2. Majority Node Failure:**
- **Impact:** Loss of quorum; streams become read-only
- **Action:** Immediate restoration of nodes to achieve quorum
- **Recovery:** Manual intervention required

**3. Complete Cluster Failure:**
- **Impact:** Service outage
- **Action:** Failover to DR region via gateway
- **Recovery:** Restore from backups if necessary

**4. Data Corruption:**
- **Impact:** Specific stream affected
- **Action:** Restore from backup
- **Recovery:** Restore latest uncorrupted backup

### Testing Recommendations

**Monthly:**
- Failover test to DR region
- Single node failure simulation

**Quarterly:**
- Complete cluster failure simulation
- Backup restore validation
- RTO/RPO measurement

**Annually:**
- Full disaster recovery drill
- Update DR documentation
- Review and update procedures

---

## Monitoring & Observability

### NATS Monitoring Endpoints

NATS provides a lightweight HTTP monitoring server:

```conf
http_port: 8222
```

**Available Endpoints:**
- `/varz` - General server information
- `/connz` - Connection information
- `/routez` - Routing information
- `/gatewayz` - Gateway information
- `/leafz` - Leaf node information
- `/subsz` - Subscription information
- `/jsz` - JetStream information
- `/accountz` - Account information
- `/healthz` - Health check endpoint

⚠️ **CRITICAL SECURITY:** Monitoring endpoint has **NO authentication/authorization**.

**Production Security:**
```conf
http: "127.0.0.1:8222"  # Bind to localhost only
```

Use reverse proxy or firewall rules to restrict access.

### NATS Surveyor (Recommended)

**NATS Surveyor** polls NATS servers and exports metrics to Prometheus:

**Features:**
- Single exporter for entire NATS deployment
- No sidecars required
- Automatic discovery of servers in cluster
- JetStream metrics included

**Installation:**

```bash
# Docker
docker run -d \
  --name nats-surveyor \
  -p 7777:7777 \
  natsio/nats-surveyor:latest \
  -s nats://nats-server:4222 \
  -creds /creds/surveyor.creds
```

**Kubernetes (Helm):**

```bash
helm repo add nats https://nats-io.github.io/k8s/helm/charts/
helm install surveyor nats/surveyor \
  --set surveyor.credentials.secretName=nats-surveyor-creds
```

### Prometheus Integration

**Prometheus scrape configuration:**

```yaml
scrape_configs:
  - job_name: 'nats-surveyor'
    static_configs:
      - targets: ['surveyor:7777']
```

**Key Metrics to Monitor:**

**Server Health:**
- `nats_core_mem_bytes` - Memory usage
- `nats_core_cpu_percentage` - CPU usage
- `nats_core_connections` - Active connections
- `nats_core_total_connections` - Total connections

**JetStream:**
- `nats_jetstream_streams` - Number of streams
- `nats_jetstream_stream_messages` - Messages per stream
- `nats_jetstream_stream_bytes` - Storage per stream
- `nats_jetstream_consumer_ack_pending` - Pending acknowledgments

**Cluster:**
- `nats_core_route_count` - Cluster routes
- `nats_core_gateway_count` - Gateway connections

### Grafana Dashboards

Import official NATS dashboards:
- **NATS Server Dashboard** - Server metrics
- **JetStream Dashboard** - Stream/consumer metrics
- **Surveyor Dashboard** - Cluster-wide overview

Download from: https://grafana.com/grafana/dashboards/?search=nats

### Logging Configuration

**Structured Logging to File:**

```conf
logfile: "/var/log/nats/nats.log"
log_size_limit: 104857600  # 100MB
max_traced_msg_len: 1024
debug: false
trace: false
logtime: true
```

**Log Levels:**
- **Production:** `debug: false, trace: false` (log errors, warnings, info)
- **Troubleshooting:** `debug: true` (detailed logs)
- **Never in production:** `trace: true` (message payload logging - security risk)

**Centralized Logging (2025 Best Practice):**

Ship logs to centralized platform:
- **OpenObserve** (2025 recommended) - Real-time log analysis
- **ELK Stack** - Elasticsearch, Logstash, Kibana
- **Splunk** - Enterprise SIEM
- **Datadog** - SaaS monitoring

**Example: Fluent Bit to OpenObserve**

```yaml
# fluent-bit.conf
[INPUT]
    Name tail
    Path /var/log/nats/*.log
    Parser json

[OUTPUT]
    Name http
    Match *
    Host openobserve.example.com
    Port 5080
    URI /api/default/nats/_json
    Format json
    tls On
    tls.verify On
```

### Audit Logging

Enable JetStream audit events:

```bash
# View audit events
nats events --account payments-service
```

**Audit Events Include:**
- Stream creation/deletion
- Consumer creation/deletion
- Account updates
- User authentication events
- Authorization failures

**Authentication Audit Logging (2025 Enhancement):**

NATS is actively enhancing authentication event logging for compliance:
- Structured authentication event logging
- Failed authentication tracking (credential expiry, misconfiguration)
- Brute force detection support
- Access pattern analysis

**Implementation (when available):**
```conf
authorization {
  audit_logging {
    enabled: true
    events: ["auth_success", "auth_failure", "permission_denied"]
    destination: "audit.>"
  }
}
```

### Alerting Rules (Prometheus)

**Critical Alerts:**

```yaml
groups:
  - name: nats_critical
    rules:
      - alert: NATSServerDown
        expr: up{job="nats-surveyor"} == 0
        for: 1m
        labels:
          severity: critical
        annotations:
          summary: "NATS server {{ $labels.instance }} is down"

      - alert: NATSClusterNoQuorum
        expr: nats_jetstream_cluster_size - nats_jetstream_cluster_peers_offline < (nats_jetstream_cluster_size / 2 + 1)
        for: 1m
        labels:
          severity: critical
        annotations:
          summary: "NATS cluster has lost quorum"

      - alert: NATSMemoryHigh
        expr: nats_core_mem_bytes / 1024 / 1024 / 1024 > 6
        for: 5m
        labels:
          severity: warning
        annotations:
          summary: "NATS server {{ $labels.instance }} memory usage > 6GB"

      - alert: NATSStreamLagHigh
        expr: nats_jetstream_consumer_num_pending > 10000
        for: 5m
        labels:
          severity: warning
        annotations:
          summary: "Consumer {{ $labels.consumer }} has high lag"
```

### Health Checks

**Kubernetes Liveness/Readiness:**

```yaml
livenessProbe:
  httpGet:
    path: /healthz
    port: 8222
  initialDelaySeconds: 10
  periodSeconds: 10

readinessProbe:
  httpGet:
    path: /healthz
    port: 8222
  initialDelaySeconds: 5
  periodSeconds: 5
```

---

## Network Security

### Port Configuration

**Default Ports:**
- **4222** - Client connections
- **6222** - Cluster routing
- **7222** - Gateway connections
- **8222** - HTTP monitoring

**Firewall Rules (Production):**

```plaintext
# Client connections (from application network)
ALLOW TCP 4222 FROM application-subnet

# Cluster routing (between NATS nodes only)
ALLOW TCP 6222 FROM nats-cluster-subnet

# Gateway connections (between geographic clusters)
ALLOW TCP 7222 FROM nats-gateway-subnet

# Monitoring (from monitoring tools only, or localhost)
ALLOW TCP 8222 FROM monitoring-subnet
# OR
DENY TCP 8222 FROM 0.0.0.0/0  # Block external access
```

### Monitoring Port Security

⚠️ **CRITICAL:** The monitoring port (8222) has **NO authentication**.

**Best Practices:**

1. **Bind to localhost only:**
```conf
http: "127.0.0.1:8222"
```

2. **Use reverse proxy with authentication:**
```nginx
server {
  listen 443 ssl;
  server_name nats-monitoring.example.com;

  ssl_certificate /etc/ssl/certs/monitoring.crt;
  ssl_certificate_key /etc/ssl/private/monitoring.key;

  auth_basic "NATS Monitoring";
  auth_basic_user_file /etc/nginx/.htpasswd;

  location / {
    proxy_pass http://127.0.0.1:8222;
  }
}
```

3. **Restrict at firewall level**
4. **Monitor access logs** for unauthorized attempts

### Network Segmentation

**Recommended Network Architecture:**

```
┌─────────────────────────────────────────────┐
│  Application Tier (DMZ)                     │
│  - API Gateways                             │
│  - Microservices                            │
│  └─── Access to Port 4222 (TLS) ───────┐   │
└─────────────────────────────────────────┘   │
                                              │
┌─────────────────────────────────────────┐   │
│  NATS Cluster (Secured Private Network) │◄──┘
│  - NATS Servers (Ports 4222, 6222)     │
│  - Monitoring (Port 8222, localhost)    │
│  └─── Gateway Port 7222 ───────────┐   │
└─────────────────────────────────────┘   │
                                          │
┌─────────────────────────────────────┐   │
│  Remote Clusters (Gateway)          │◄──┘
│  - Geographic redundancy            │
└─────────────────────────────────────┘
```

**Security Zones:**
- **DMZ:** Application tier with controlled NATS access
- **Private:** NATS cluster nodes (no public access)
- **Monitoring:** Separate network for monitoring tools

### DDoS Protection

1. **Connection limits:**
```conf
max_connections: 10000
max_subscriptions: 1000000
max_payload: 1048576  # 1MB
```

2. **Rate limiting:**
```conf
# Limit connections per IP (requires reverse proxy or load balancer)
```

3. **Account-level limits:**
```bash
nsc edit account payments-service \
  --max-connections 1000 \
  --max-subscriptions 10000 \
  --max-payload 1MB \
  --max-data 10GB
```

### IP Allowlisting (When Required)

Use external firewall/security groups for IP allowlisting rather than application-level restrictions.

For advanced use cases, combine with Auth Callout to verify source IP.

---

## Kubernetes Deployment

### Helm Installation

**Add NATS Helm Repository:**

```bash
helm repo add nats https://nats-io.github.io/k8s/helm/charts/
helm repo update
```

### Production Configuration

**values.yaml:**

```yaml
# Production NATS with JetStream, TLS, and JWT
config:
  cluster:
    enabled: true
    replicas: 3

  jetstream:
    enabled: true
    fileStore:
      pvc:
        size: 100Gi
        storageClassName: fast-ssd
    memStore:
      enabled: true
      maxSize: 6Gi

  # Resource limits
  limits:
    maxPayload: 1MB
    maxConnections: 10000

# Pod resources
resources:
  requests:
    cpu: "2"
    memory: "8Gi"
  limits:
    cpu: "4"
    memory: "8Gi"

# TLS configuration
nats:
  tls:
    enabled: true
    secretName: nats-tls-secret
    verify: true

  # JWT authentication
  auth:
    enabled: true
    resolver:
      type: full
      configMap:
        name: nats-jwt-resolver
    systemAccount: SYS

# Monitoring
monitoring:
  enabled: true
  port: 8222
  # Bind to cluster IP (not exposed publicly)
  bindToClusterIP: true

# Anti-affinity for HA
affinity:
  podAntiAffinity:
    requiredDuringSchedulingIgnoredDuringExecution:
      - labelSelector:
          matchExpressions:
            - key: app.kubernetes.io/name
              operator: In
              values:
                - nats
        topologyKey: kubernetes.io/hostname

# Multi-zone distribution
topologySpreadConstraints:
  - maxSkew: 1
    topologyKey: topology.kubernetes.io/zone
    whenUnsatisfiable: DoNotSchedule
    labelSelector:
      matchLabels:
        app.kubernetes.io/name: nats

# Service
service:
  enabled: true
  type: ClusterIP
  ports:
    client:
      port: 4222
    cluster:
      port: 6222
    monitoring:
      port: 8222
    gateway:
      port: 7222

# Gateway configuration for super-cluster
gateway:
  enabled: true
  name: "us-east"
  gateways:
    - name: "us-west"
      url: "nats://nats-us-west.nats.svc.cluster.local:7222"
    - name: "eu-central"
      url: "nats://nats-eu-central.nats.svc.cluster.local:7222"
```

### Deploy NATS

```bash
# Create namespace
kubectl create namespace nats

# Create TLS secret
kubectl create secret tls nats-tls-secret \
  --cert=nats-server.crt \
  --key=nats-server.key \
  -n nats

# Create JWT resolver ConfigMap
kubectl create configmap nats-jwt-resolver \
  --from-file=operator.jwt \
  -n nats

# Install NATS
helm install nats nats/nats \
  -f values.yaml \
  -n nats
```

### Verification

```bash
# Check pod status
kubectl get pods -n nats

# Check logs
kubectl logs -n nats nats-0

# Port-forward for testing
kubectl port-forward -n nats svc/nats 4222:4222

# Test connection
nats-cli --server=localhost:4222 --creds=user.creds pub test "Hello NATS"
```

### NATS Surveyor Deployment

```bash
helm install surveyor nats/surveyor \
  --set surveyor.nats.url=nats://nats.nats.svc.cluster.local:4222 \
  --set surveyor.credentials.secret.name=surveyor-creds \
  -n nats
```

### Service Mesh Integration

**Linkerd Example:**

```yaml
apiVersion: v1
kind: Service
metadata:
  name: nats
  namespace: nats
  annotations:
    config.linkerd.io/skip-outbound-ports: "6222,7222"  # Skip cluster/gateway
spec:
  ports:
    - name: client
      port: 4222
      targetPort: 4222
  selector:
    app.kubernetes.io/name: nats
```

### Backup CronJob

```yaml
apiVersion: batch/v1
kind: CronJob
metadata:
  name: nats-backup
  namespace: nats
spec:
  schedule: "0 */4 * * *"  # Every 4 hours
  jobTemplate:
    spec:
      template:
        spec:
          containers:
            - name: backup
              image: natsio/nats-box:latest
              command:
                - /bin/sh
                - -c
                - |
                  nats stream backup critical-data \
                    --server nats://nats:4222 \
                    --creds /creds/backup.creds \
                    --data > /backups/critical-data-$(date +%Y%m%d-%H%M%S).tar.gz
              volumeMounts:
                - name: creds
                  mountPath: /creds
                - name: backups
                  mountPath: /backups
          volumes:
            - name: creds
              secret:
                secretName: backup-creds
            - name: backups
              persistentVolumeClaim:
                claimName: nats-backups
          restartPolicy: OnFailure
```

---

## Additional Resources

### Official Documentation
- **NATS Documentation:** https://docs.nats.io/
- **NATS Security:** https://docs.nats.io/nats-concepts/security
- **JetStream Guide:** https://docs.nats.io/nats-concepts/jetstream
- **NSC Tool:** https://nats-io.github.io/nsc/

### Tools
- **nsc** - JWT/NKey management CLI
- **nats-cli** - NATS administration CLI
- **nats-surveyor** - Prometheus exporter
- **nats-box** - Docker image with NATS tools

### Community
- **GitHub:** https://github.com/nats-io
- **Slack:** https://natsio.slack.com
- **Forum:** https://github.com/nats-io/nats-server/discussions

### Third-Party Security Audit
NATS underwent third-party security audit by **Trail of Bits** (engagement by Open Source Technology Improvement Fund - OSTIF).

---

## Summary Checklist

**Architecture:**
- [ ] Super-cluster designed with gateway topology
- [ ] JetStream cluster sized (3 or 5 nodes)
- [ ] Multi-zone distribution configured

**Security:**
- [ ] JWT authentication configured with nsc
- [ ] Subject-level authorization defined
- [ ] TLS 1.2+ enabled for all connections
- [ ] Mutual TLS configured for cluster/gateway
- [ ] Encryption at rest enabled (ChaCha20-Poly1305)
- [ ] Monitoring port secured (localhost or authenticated proxy)

**Compliance:**
- [ ] Data classification implemented
- [ ] Audit logging enabled
- [ ] Retention policies configured
- [ ] Access control policies documented
- [ ] Encryption key management procedures defined

**High Availability:**
- [ ] R3 or R5 replication for critical streams
- [ ] Cross-region stream mirroring configured
- [ ] Backup automation implemented
- [ ] DR procedures documented and tested

**Monitoring:**
- [ ] NATS Surveyor deployed
- [ ] Prometheus scraping configured
- [ ] Grafana dashboards imported
- [ ] Alerting rules defined
- [ ] Centralized logging configured

**Operations:**
- [ ] Kubernetes deployment via Helm
- [ ] Resource limits configured
- [ ] Anti-affinity rules applied
- [ ] Certificate rotation procedures defined
- [ ] Runbooks documented

---

**Document Version:** 1.0
**Last Updated:** 2025
**Maintained By:** Infrastructure Team
**Review Cycle:** Quarterly
