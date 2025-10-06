# C4 Model - Deployment Diagram

## Surge - Multi-Cloud Deployment Architecture

### Overview
The Deployment diagram shows how containers (from the Container diagram) are deployed to infrastructure. This architecture demonstrates a distributed multi-cloud deployment across AWS, Azure, and GCP with cloud-agnostic technologies, fronted by a globally distributed CDN for the React application.

### High-Level Deployment Diagram

```mermaid
C4Deployment
    title Multi-Cloud Deployment - Surge

    Deployment_Node(internet, "Internet", "Global") {
        Deployment_Node(cdn, "Cloudflare CDN", "Global CDN Network") {
            Container(cdnCache, "CDN Cache", "Serves React SPA from 200+ PoPs")
            Container(globalDns, "Global Load Balancer", "DNS-based routing to API edge")
        }
        Deployment_Node(storage, "Object Storage", "Multi-cloud") {
            Container(s3, "S3/Blob/GCS", "Origin for React app static files")
        }
    }

    Deployment_Node(edge, "Edge Locations", "Multiple Geographic Regions") {
        Deployment_Node(edgeK8s, "Edge Kubernetes", "Lightweight K8s") {
            Container(edgeYarp, "Edge YARP", "Geo + tenant routing")
        }
    }

    Deployment_Node(aws, "AWS", "us-east-1, eu-west-1") {
        Deployment_Node(eks, "EKS Cluster", "Kubernetes 1.28+") {
            Deployment_Node(yarpPods, "YARP Pods") {
                Container(awsYarp, "Regional YARP", "API Gateway")
            }
            Deployment_Node(orleansPods, "Orleans Silos") {
                Container(awsOrleans, "Agent Orchestration", "ASP.NET Core + Orleans")
            }
            Deployment_Node(keycloakPods, "Keycloak Pods") {
                Container(awsKeycloak, "Keycloak", "Identity Provider")
            }
            Deployment_Node(natsPods, "NATS Pods") {
                Container(awsNats, "NATS Cluster", "JetStream")
            }
            Deployment_Node(postgresPods, "PostgreSQL Pods") {
                ContainerDb(awsPostgres, "PostgreSQL", "CloudNativePG")
            }
            Deployment_Node(cassandraPods, "Cassandra Pods") {
                ContainerDb(awsCassandra, "Cassandra", "K8ssandra")
            }
        }
        Deployment_Node(awsServices, "AWS Services") {
            System_Ext(bedrock, "AWS Bedrock", "LLM APIs")
            System_Ext(sagemaker, "SageMaker", "Custom models")
        }
    }

    Deployment_Node(azure, "Azure", "East US, West Europe") {
        Deployment_Node(aks, "AKS Cluster", "Kubernetes 1.28+") {
            Deployment_Node(azYarpPods, "YARP Pods") {
                Container(azureYarp, "Regional YARP", "API Gateway")
            }
            Deployment_Node(azOrleansPods, "Orleans Silos") {
                Container(azureOrleans, "Agent Orchestration", "ASP.NET Core + Orleans")
            }
            Deployment_Node(azKeycloakPods, "Keycloak Pods") {
                Container(azureKeycloak, "Keycloak", "Identity Provider")
            }
            Deployment_Node(azNatsPods, "NATS Pods") {
                Container(azureNats, "NATS Cluster", "JetStream")
            }
            Deployment_Node(azPostgresPods, "PostgreSQL Pods") {
                ContainerDb(azurePostgres, "PostgreSQL", "CloudNativePG")
            }
            Deployment_Node(azCassandraPods, "Cassandra Pods") {
                ContainerDb(azureCassandra, "Cassandra", "K8ssandra")
            }
        }
        Deployment_Node(azureServices, "Azure Services") {
            System_Ext(azureOpenai, "Azure OpenAI", "GPT-4, etc.")
        }
    }

    Deployment_Node(gcp, "GCP", "us-central1, europe-west1") {
        Deployment_Node(gke, "GKE Cluster", "Kubernetes 1.28+") {
            Deployment_Node(gcpYarpPods, "YARP Pods") {
                Container(gcpYarp, "Regional YARP", "API Gateway")
            }
            Deployment_Node(gcpOrleansPods, "Orleans Silos") {
                Container(gcpOrleans, "Agent Orchestration", "ASP.NET Core + Orleans")
            }
            Deployment_Node(gcpKeycloakPods, "Keycloak Pods") {
                Container(gcpKeycloak, "Keycloak", "Identity Provider")
            }
            Deployment_Node(gcpNatsPods, "NATS Pods") {
                Container(gcpNats, "NATS Cluster", "JetStream")
            }
            Deployment_Node(gcpPostgresPods, "PostgreSQL Pods") {
                ContainerDb(gcpPostgres, "PostgreSQL", "CloudNativePG")
            }
            Deployment_Node(gcpCassandraPods, "Cassandra Pods") {
                ContainerDb(gcpCassandra, "Cassandra", "K8ssandra")
            }
        }
        Deployment_Node(gcpServices, "GCP Services") {
            System_Ext(vertexAi, "Vertex AI", "PaLM 2, custom models")
        }
    }

    Rel(globalDns, edgeYarp, "Routes to nearest edge", "HTTPS")
    Rel(edgeYarp, awsYarp, "Routes to AWS", "HTTPS")
    Rel(edgeYarp, azureYarp, "Routes to Azure", "HTTPS")
    Rel(edgeYarp, gcpYarp, "Routes to GCP", "HTTPS")

    Rel(awsYarp, awsOrleans, "API calls", "HTTPS/gRPC")
    Rel(awsOrleans, awsPostgres, "State/clustering", "PostgreSQL")
    Rel(awsOrleans, awsCassandra, "Events", "CQL")
    Rel(awsOrleans, awsNats, "Messaging", "NATS")
    Rel(awsOrleans, bedrock, "Model calls", "HTTPS")

    UpdateLayoutConfig($c4ShapeInRow="2", $c4BoundaryInRow="1")
```

### Infrastructure Details

## Frontend Deployment

### CDN (Cloudflare CDN)

**Purpose**: Global content delivery for React application

**Architecture**:
- **Static Site Hosting**: React SPA deployed as static files
- **Origin**: Object storage (AWS S3, Azure Blob Storage, or GCS)
- **CDN**: Cloudflare (or multi-cloud: CloudFront, Azure CDN, Cloud CDN)
- **Domain**: app.surge.io

**Deployment Flow**:
```bash
# Build React app
npm run build  # Output: dist/ directory

# Upload to object storage (multi-cloud example)
# AWS
aws s3 sync dist/ s3://surge-frontend-us/

# Azure
az storage blob upload-batch -s dist/ -d surge-frontend --account-name surgecdn

# GCP
gsutil -m rsync -r dist/ gs://surge-frontend/

# Configure CDN origin
# Cloudflare: Point to S3 bucket via CNAME
# CloudFront: Create distribution with S3 origin
# Azure CDN: Point to Blob Storage endpoint
# Cloud CDN: Point to GCS bucket
```

**CDN Configuration**:
- **Caching**: Cache all assets (HTML, JS, CSS, images)
- **Cache TTL**: 1 hour for HTML, 1 year for versioned assets (with cache busting)
- **Compression**: Brotli + gzip
- **HTTP/3**: Enabled (QUIC)
- **Invalidation**: Purge cache on new deployments
- **Security Headers**:
  ```
  Content-Security-Policy: default-src 'self' https://api.surge.io https://auth.surge.io
  X-Frame-Options: DENY
  X-Content-Type-Options: nosniff
  Strict-Transport-Security: max-age=31536000; includeSubDomains
  ```

**React Router Configuration**:
```typescript
// router.tsx
import { createBrowserRouter, RouterProvider } from "react-router-dom";

const router = createBrowserRouter([
  {
    path: "/",
    element: <RootLayout />,
    loader: async () => {
      // Client-side data fetching
      const response = await fetch("https://api.surge.io/api/dashboard", {
        headers: { Authorization: `Bearer ${getToken()}` }
      });
      return response.json();
    },
    children: [
      {
        path: "agents/:id",
        element: <AgentChat />,
        loader: async ({ params }) => {
          const response = await fetch(`https://api.surge.io/api/agents/${params.id}`, {
            headers: { Authorization: `Bearer ${getToken()}` }
          });
          return response.json();
        }
      }
    ]
  }
]);

// Framework mode with client-side loaders only
export default function App() {
  return <RouterProvider router={router} />;
}
```

**Multi-Cloud Origin Strategy**:
- **Primary**: AWS S3 (us-east-1)
- **Failover**: Azure Blob Storage (East US) or GCS (us-central1)
- **CDN Health Checks**: Automatic failover to backup origin

**Performance**:
- **TTFB** (Time to First Byte): < 50ms globally (CDN edge)
- **FCP** (First Contentful Paint): < 1s
- **TTI** (Time to Interactive): < 2s

---

## Edge Layer Deployment

### Global DNS Load Balancer (Cloudflare)

**Purpose**: DNS-based geographic routing for API requests

**Configuration**:
- **Anycast DNS**: Responds from nearest Cloudflare PoP
- **Health Checks**: Monitor edge YARP endpoints
- **Traffic Policies**:
  - Geo-routing: Route to nearest edge location
  - Weighted routing: A/B testing and canary deployments
  - Failover: Automatic failover to healthy regions
- **DDoS Protection**: Cloudflare WAF and rate limiting
- **SSL/TLS**: Managed certificates, TLS 1.3

**DNS Records**:
```
# Frontend
app.surge.io → Cloudflare CDN (CNAME to CDN)
  └─ Serves React SPA from 200+ PoPs globally

# API
api.surge.io → Cloudflare Anycast (A record)
├─ Edge: US East (YARP) → 192.0.2.1
├─ Edge: US West (YARP) → 192.0.2.2
├─ Edge: EU West (YARP) → 192.0.2.3
└─ Edge: Asia Pacific (YARP) → 192.0.2.4

# Auth
auth.surge.io → Regional Keycloak endpoints
```

**Alternative Options**:
- **NS1**: Advanced traffic steering, API-driven DNS
- **Azure Traffic Manager**: If Azure-centric
- **AWS Route 53**: If AWS-centric

### Edge YARP Deployment

**Purpose**: Intelligent routing to regional data centers

**Deployment Locations**:
- US East (AWS us-east-1 Local Zone or similar)
- US West (GCP us-west1)
- EU West (Azure West Europe)
- Asia Pacific (GCP asia-southeast1)

**Infrastructure**:
- **Kubernetes**: Lightweight K8s (K3s, MicroK8s) or managed edge compute
- **Compute**:
  - AWS: Outposts / Local Zones
  - Azure: Azure Stack Edge
  - GCP: Distributed Cloud Edge
  - Cloudflare: Workers (alternative)

**YARP Configuration**:
```json
{
  "ReverseProxy": {
    "Routes": {
      "tenant-eu-route": {
        "ClusterId": "azure-eu-cluster",
        "Match": {
          "Headers": [
            { "Name": "X-Tenant-Id", "Values": ["tenant-eu-*"], "Mode": "Prefix" }
          ]
        }
      },
      "tenant-us-route": {
        "ClusterId": "aws-us-cluster",
        "Match": {
          "Headers": [
            { "Name": "X-Tenant-Id", "Values": ["tenant-us-*"], "Mode": "Prefix" }
          ]
        }
      },
      "default-route": {
        "ClusterId": "nearest-cluster",
        "Match": { "Path": "/{**catch-all}" }
      }
    },
    "Clusters": {
      "azure-eu-cluster": {
        "Destinations": {
          "azure-eu-dc": { "Address": "https://api-eu.azure.aiagent.internal" }
        }
      },
      "aws-us-cluster": {
        "Destinations": {
          "aws-us-dc": { "Address": "https://api-us.aws.aiagent.internal" }
        }
      }
    }
  }
}
```

**Scaling**:
- Horizontal Pod Autoscaler (HPA): 3-10 replicas
- Metrics: CPU > 70%, request rate > 1000 rps

---

## Regional Data Center Deployments

### AWS Deployment (us-east-1, eu-west-1)

#### Infrastructure

**Amazon EKS (Elastic Kubernetes Service)**
- **Version**: 1.28+
- **Node Groups**:
  - **Compute Optimized** (c6i.2xlarge): YARP, Orleans silos
  - **Memory Optimized** (r6i.2xlarge): Keycloak, NATS
  - **Storage Optimized** (i4i.2xlarge): Cassandra nodes
- **Networking**:
  - VPC with private subnets (no public IPs for workloads)
  - NAT Gateway for internet egress
  - VPC Peering for cross-region communication
- **Add-ons**:
  - AWS Load Balancer Controller (ALB/NLB integration)
  - EBS CSI Driver (persistent volumes)
  - Amazon VPC CNI (pod networking)

**Storage**:
- **PostgreSQL**: EBS gp3 volumes (3000 IOPS, 125 MB/s)
- **Cassandra**: EBS io2 volumes or instance store (NVMe SSD)
- **Backups**: AWS Backup (automated snapshots to S3)

**Networking**:
- **Ingress**: Network Load Balancer (NLB) → YARP
- **Service Mesh**: Istio or Linkerd (mTLS between services)
- **DNS**: Route 53 private hosted zone (internal service discovery)

#### Kubernetes Workloads

**YARP (Regional API Gateway)**
```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: yarp-gateway
spec:
  replicas: 3
  selector:
    matchLabels:
      app: yarp-gateway
  template:
    metadata:
      labels:
        app: yarp-gateway
    spec:
      containers:
      - name: yarp
        image: aiagent/yarp:1.0.0
        ports:
        - containerPort: 8080
        resources:
          requests:
            cpu: 500m
            memory: 512Mi
          limits:
            cpu: 2000m
            memory: 2Gi
        livenessProbe:
          httpGet:
            path: /health/live
            port: 8080
        readinessProbe:
          httpGet:
            path: /health/ready
            port: 8080
---
apiVersion: v1
kind: Service
metadata:
  name: yarp-gateway
  annotations:
    service.beta.kubernetes.io/aws-load-balancer-type: "nlb"
spec:
  type: LoadBalancer
  selector:
    app: yarp-gateway
  ports:
  - port: 443
    targetPort: 8080
```

**Agent Orchestration Service (Orleans)**
```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: agent-orchestrator
spec:
  replicas: 5  # Orleans silos
  selector:
    matchLabels:
      app: agent-orchestrator
  template:
    metadata:
      labels:
        app: agent-orchestrator
    spec:
      containers:
      - name: orleans-silo
        image: aiagent/orchestrator:1.0.0
        ports:
        - containerPort: 8080  # HTTP API
        - containerPort: 11111 # Orleans silo-to-silo
        - containerPort: 30000 # Orleans gateway
        env:
        - name: ORLEANS_CLUSTER_ID
          value: "aiagent-aws-us-east-1"
        - name: POSTGRES_CONNECTION
          valueFrom:
            secretKeyRef:
              name: postgres-credentials
              key: connection-string
        - name: CASSANDRA_CONTACT_POINTS
          value: "cassandra-service:9042"
        - name: NATS_URL
          value: "nats://nats-service:4222"
        resources:
          requests:
            cpu: 1000m
            memory: 2Gi
          limits:
            cpu: 4000m
            memory: 8Gi
---
apiVersion: v1
kind: Service
metadata:
  name: agent-orchestrator
spec:
  type: ClusterIP
  selector:
    app: agent-orchestrator
  ports:
  - name: http
    port: 8080
    targetPort: 8080
  - name: orleans-silo
    port: 11111
    targetPort: 11111
  - name: orleans-gateway
    port: 30000
    targetPort: 30000
```

**PostgreSQL (CloudNativePG)**
```yaml
apiVersion: postgresql.cnpg.io/v1
kind: Cluster
metadata:
  name: aiagent-postgres
spec:
  instances: 3  # Primary + 2 replicas
  imageName: ghcr.io/cloudnative-pg/postgresql:15.3

  postgresql:
    parameters:
      max_connections: "500"
      shared_buffers: "4GB"
      effective_cache_size: "12GB"
      work_mem: "16MB"
      maintenance_work_mem: "1GB"

  bootstrap:
    initdb:
      database: aiagent
      owner: aiagent
      postInitSQL:
        - CREATE EXTENSION IF NOT EXISTS vector;
        - CREATE EXTENSION IF NOT EXISTS btree_gin;

  storage:
    size: 500Gi
    storageClass: gp3

  backup:
    barmanObjectStore:
      destinationPath: s3://aiagent-backups-us-east-1/postgres
      s3Credentials:
        accessKeyId:
          name: aws-credentials
          key: ACCESS_KEY_ID
        secretAccessKey:
          name: aws-credentials
          key: SECRET_ACCESS_KEY
    retentionPolicy: "30d"

  monitoring:
    enablePodMonitor: true
```

**Cassandra (K8ssandra)**
```yaml
apiVersion: k8ssandra.io/v1alpha1
kind: K8ssandraCluster
metadata:
  name: aiagent-cassandra
spec:
  cassandra:
    clusterName: aiagent-aws-us-east-1
    version: 4.1.3
    datacenters:
    - name: dc1
      size: 3  # 3 nodes
      storageConfig:
        cassandraDataVolumeClaimSpec:
          storageClassName: io2
          accessModes:
          - ReadWriteOnce
          resources:
            requests:
              storage: 1Ti
      config:
        jvmOptions:
          heapSize: 16Gi
      resources:
        requests:
          cpu: 4000m
          memory: 32Gi
        limits:
          cpu: 8000m
          memory: 32Gi

  stargate:
    enabled: true
    size: 2  # API layer for CQL

  reaper:
    enabled: true  # Automated repairs

  medusa:
    enabled: true
    storageProperties:
      storageProvider: s3
      bucketName: aiagent-backups-us-east-1
      prefix: cassandra
```

**NATS (JetStream)**
```yaml
apiVersion: nats.io/v1alpha2
kind: NatsCluster
metadata:
  name: aiagent-nats
spec:
  size: 3  # 3-node cluster
  version: "2.10.4"

  natsConfig:
    jetstream:
      enabled: true
      memoryStore:
        maxSize: 8Gi
      fileStore:
        maxSize: 100Gi
        storageClassName: gp3

  pod:
    resources:
      requests:
        cpu: 500m
        memory: 2Gi
      limits:
        cpu: 2000m
        memory: 8Gi

  auth:
    enabled: true
    tlsVerify: true
```

**Keycloak**
```yaml
apiVersion: apps/v1
kind: StatefulSet
metadata:
  name: keycloak
spec:
  replicas: 3
  serviceName: keycloak
  selector:
    matchLabels:
      app: keycloak
  template:
    metadata:
      labels:
        app: keycloak
    spec:
      containers:
      - name: keycloak
        image: quay.io/keycloak/keycloak:23.0
        args:
        - start
        - --db=postgres
        - --db-url-host=aiagent-postgres-rw  # CloudNativePG service
        - --db-username=keycloak
        - --db-password=$(POSTGRES_PASSWORD)
        - --hostname=auth.aiagent.io
        - --proxy=edge
        env:
        - name: POSTGRES_PASSWORD
          valueFrom:
            secretKeyRef:
              name: keycloak-db-secret
              key: password
        - name: KEYCLOAK_ADMIN
          value: admin
        - name: KEYCLOAK_ADMIN_PASSWORD
          valueFrom:
            secretKeyRef:
              name: keycloak-admin-secret
              key: password
        ports:
        - containerPort: 8080
        resources:
          requests:
            cpu: 500m
            memory: 1Gi
          limits:
            cpu: 2000m
            memory: 4Gi
```

#### AWS-Specific Services

**AWS Bedrock**
- **Purpose**: Managed LLM APIs (Claude, Llama, Titan, etc.)
- **Integration**: HTTP API calls from Agent Runtime
- **Authentication**: IAM roles for service accounts (IRSA)
- **Configuration**:
  ```yaml
  apiVersion: v1
  kind: ServiceAccount
  metadata:
    name: agent-runtime
    annotations:
      eks.amazonaws.com/role-arn: arn:aws:iam::123456789012:role/BedrockAccessRole
  ```

**AWS SageMaker**
- **Purpose**: Custom fine-tuned models
- **Integration**: Real-time endpoints via HTTPS
- **Cost Optimization**: Use Serverless Inference for variable load

**Monitoring & Logging**
- **CloudWatch**: Container Insights for EKS metrics
- **X-Ray**: Distributed tracing (alternative to Jaeger)
- **CloudWatch Logs**: Centralized logging with log groups

---

### Azure Deployment (East US, West Europe)

#### Infrastructure

**Azure Kubernetes Service (AKS)**
- **Version**: 1.28+
- **Node Pools**:
  - **System**: Standard_D4s_v5 (control plane workloads)
  - **Compute**: Standard_F8s_v2 (YARP, Orleans)
  - **Memory**: Standard_E8s_v5 (Keycloak, NATS)
  - **Storage**: Standard_L8s_v3 (Cassandra, NVMe)
- **Networking**:
  - Azure CNI (advanced networking)
  - Private cluster (no public API server)
  - Virtual Network with service endpoints
- **Add-ons**:
  - Application Gateway Ingress Controller
  - Azure Disk CSI Driver
  - Azure Monitor for containers

**Storage**:
- **PostgreSQL**: Premium SSD (P30, 1TB, 5000 IOPS)
- **Cassandra**: Ultra Disk or NVMe (L-series VMs)
- **Backups**: Azure Backup (snapshots to Blob Storage)

**Networking**:
- **Ingress**: Application Gateway + WAF
- **Service Mesh**: Istio or Linkerd
- **DNS**: Azure Private DNS Zone

#### Azure-Specific Services

**Azure OpenAI Service**
- **Purpose**: GPT-4, GPT-3.5, embeddings
- **Integration**: REST API with API key or Entra ID auth
- **Deployment**: Provisioned throughput for predictable latency
- **Configuration**:
  ```csharp
  var client = new OpenAIClient(
      new Uri("https://aiagent.openai.azure.com/"),
      new AzureKeyCredential(apiKey)
  );
  ```

**Azure Monitor**
- **Application Insights**: APM for .NET applications
- **Log Analytics**: Centralized logging with KQL queries
- **Alerts**: Metric alerts and log-based alerts

**Azure Key Vault**
- **Purpose**: Secrets management (DB passwords, API keys)
- **Integration**: CSI driver for Kubernetes secrets

---

### GCP Deployment (us-central1, europe-west1)

#### Infrastructure

**Google Kubernetes Engine (GKE)**
- **Version**: 1.28+ (Autopilot or Standard)
- **Node Pools**:
  - **Compute**: n2-standard-8 (YARP, Orleans)
  - **Memory**: n2-highmem-8 (Keycloak, NATS)
  - **Storage**: n2d-standard-8 with local SSDs (Cassandra)
- **Networking**:
  - VPC-native cluster
  - Private cluster (control plane not publicly accessible)
  - Cloud NAT for egress
- **Add-ons**:
  - GKE Gateway Controller (Ingress)
  - Compute Engine Persistent Disk CSI Driver
  - GKE Workload Identity

**Storage**:
- **PostgreSQL**: SSD Persistent Disk (pd-ssd, 500GB)
- **Cassandra**: Local SSD or SSD Persistent Disk
- **Backups**: Cloud Storage buckets

**Networking**:
- **Ingress**: GKE Gateway API + Cloud Armor (WAF)
- **Service Mesh**: Anthos Service Mesh (Istio-based)
- **DNS**: Cloud DNS private zones

#### GCP-Specific Services

**Vertex AI**
- **Purpose**: PaLM 2, Gemini, custom models
- **Integration**: REST API with service account auth
- **Deployment**: Online prediction endpoints
- **Configuration**:
  ```csharp
  var credential = GoogleCredential.GetApplicationDefault();
  var client = new PredictionServiceClientBuilder {
      Credential = credential
  }.Build();
  ```

**Google Cloud Monitoring**
- **Cloud Monitoring**: Metrics and dashboards
- **Cloud Logging**: Centralized logging
- **Cloud Trace**: Distributed tracing

**Secret Manager**
- **Purpose**: Secrets management
- **Integration**: Workload Identity for pod access

---

## Cross-Cloud Architecture

### Multi-Cloud Networking

**Connectivity Options**:

1. **Public Internet (Default)**
   - TLS 1.3 encryption
   - Lower cost, higher latency
   - Suitable for async operations (event replication)

2. **Cloud Interconnects (Premium)**
   - AWS Direct Connect + Azure ExpressRoute
   - Azure ExpressRoute + GCP Interconnect
   - AWS Direct Connect + GCP Interconnect
   - Lower latency, higher bandwidth, higher cost
   - Suitable for cross-cloud Orleans clusters (not recommended initially)

**Service Mesh for Cross-Cloud**:
- **Istio Multi-Cluster**: Federate service meshes across clouds
- **Consul Connect**: Service mesh with cross-datacenter support
- **Linkerd**: Multi-cluster routing

### Data Replication Strategy

**PostgreSQL**:
- **Per-Cloud Isolation**: Each cloud has independent PostgreSQL cluster
- **Cross-Cloud Replication**: Logical replication for read replicas (optional)
- **Tenant Affinity**: Tenant data stays in assigned cloud (compliance)

**Cassandra**:
- **Multi-Datacenter Replication**: Cassandra's built-in feature
- **Topology**:
  ```
  Keyspace: aiagent_events
  Replication: {
    'class': 'NetworkTopologyStrategy',
    'aws_us_east_1': 3,
    'azure_eastus': 3,
    'gcp_us_central1': 3
  }
  ```
- **Consistency**: LOCAL_QUORUM (read/write from local DC)
- **Use Case**: Global event audit trail, disaster recovery

**NATS**:
- **Leaf Nodes**: Regional clusters connected via leaf nodes
- **JetStream Replication**: Cross-region stream replication
- **Use Case**: Cross-cloud event distribution

### Disaster Recovery

**RTO/RPO Targets**:
- **RTO** (Recovery Time Objective): < 15 minutes
- **RPO** (Recovery Point Objective): < 1 minute

**Failover Strategy**:

1. **Edge YARP**: Automatically routes to healthy data centers
2. **Orleans**: Stateless silos can failover to other clouds (if cross-cloud networking enabled)
3. **PostgreSQL**: Promote replica in alternate region (same cloud)
4. **Cassandra**: Multi-DC replication ensures availability

**Backup Strategy**:
- **PostgreSQL**: Daily full backups + WAL archiving (PITR)
- **Cassandra**: K8ssandra Medusa (incremental backups)
- **Retention**: 30 days local, 90 days offsite

**Testing**:
- Monthly chaos engineering exercises (simulate cloud failure)
- Quarterly full DR drills

---

## Deployment Automation

### GitOps Workflow

**Tools**:
- **ArgoCD**: Kubernetes continuous deployment
- **Flux**: Alternative GitOps tool

**Repository Structure**:
```
surge-platform/
├── frontend/                 # React application
│   ├── src/
│   ├── package.json
│   ├── vite.config.ts
│   └── .github/
│       └── workflows/
│           └── deploy-frontend.yml  # CI/CD for React app
├── charts/                   # Helm charts
│   ├── yarp/
│   ├── agent-orchestrator/
│   ├── keycloak/
│   └── ...
├── clusters/
│   ├── aws-us-east-1/
│   │   ├── kustomization.yaml
│   │   └── values/
│   │       ├── yarp-values.yaml
│   │       └── orchestrator-values.yaml
│   ├── azure-eastus/
│   └── gcp-us-central1/
└── base/
    ├── postgres-operator.yaml
    ├── k8ssandra-operator.yaml
    └── nats-operator.yaml
```

**Deployment Flow**:

**Frontend Deployment** (React App):
1. Developer commits to `main` branch (frontend/)
2. GitHub Actions builds React app (`npm run build`)
3. Upload dist/ to S3/Azure Blob/GCS (multi-cloud origins)
4. Invalidate CDN cache (Cloudflare purge)
5. App available at app.surge.io within seconds

**Backend Deployment** (Kubernetes services):
1. Developer commits to `main` branch
2. CI builds Docker images, pushes to registry
3. ArgoCD detects changes in Git
4. ArgoCD syncs to Kubernetes clusters (all clouds)
5. Health checks validate deployment
6. Rollback on failure

### Infrastructure as Code

**Terraform Modules**:
```
terraform/
├── modules/
│   ├── eks/             # AWS EKS module
│   ├── aks/             # Azure AKS module
│   ├── gke/             # GCP GKE module
│   └── networking/      # VPC, subnets, etc.
├── environments/
│   ├── aws-us-east-1/
│   │   ├── main.tf
│   │   └── variables.tf
│   ├── azure-eastus/
│   └── gcp-us-central1/
└── global/
    └── dns.tf           # Cloudflare DNS config
```

**Deployment**:
```bash
# Deploy frontend CDN and object storage
cd terraform/global
terraform apply  # Creates S3 buckets, CDN, DNS

# Deploy AWS infrastructure
cd terraform/environments/aws-us-east-1
terraform init
terraform plan
terraform apply

# Deploy Kubernetes workloads via ArgoCD
argocd app create surge-aws \
  --repo https://github.com/surge/platform \
  --path clusters/aws-us-east-1 \
  --dest-server https://eks-us-east-1.amazonaws.com \
  --dest-namespace surge

# Deploy React app
cd frontend
npm run build
npm run deploy  # Syncs to S3 and purges CDN cache
```

---

## Cost Optimization

### Compute

**AWS**:
- **Spot Instances**: Use for non-critical Orleans silos (70% savings)
- **Savings Plans**: 1-year commitment for predictable workloads
- **Fargate**: Consider for ephemeral agent runtimes

**Azure**:
- **Spot VMs**: Similar to AWS Spot
- **Reserved Instances**: 1-3 year commitment
- **AKS Virtual Nodes**: Azure Container Instances for burst

**GCP**:
- **Preemptible VMs**: 80% discount for interruptible workloads
- **Committed Use Discounts**: 1-3 year commitment
- **GKE Autopilot**: Pay-per-pod pricing

### Storage

- **PostgreSQL**: Use gp3 (AWS), Premium SSD (Azure), pd-ssd (GCP) only where needed
- **Cassandra**: Local SSDs for best price/performance
- **Backups**: Lifecycle policies (move to cold storage after 30 days)

### Networking

- **Data Transfer**: Keep traffic within cloud where possible
- **NAT Gateway**: Use PrivateLink/VPC Endpoints to avoid NAT costs
- **CDN**: Cache static content at edge (Cloudflare caching)

### Right-Sizing

- **Vertical Pod Autoscaler**: Automatically adjust CPU/memory requests
- **Cluster Autoscaler**: Scale nodes based on pod demand
- **Monitoring**: Track resource utilization, adjust limits

**Estimated Monthly Cost** (moderate scale):
- **Frontend CDN**: $100-$500/month (Cloudflare CDN + object storage)
- **Compute**: $5,000-$10,000 per cloud (15-30 nodes)
- **Storage**: $2,000-$5,000 per cloud (5TB total)
- **Networking**: $1,000-$3,000 per cloud
- **AI Models**: Variable ($5,000-$50,000+ depending on usage)
- **Total**: ~$40,000-$100,000/month across 3 clouds + frontend

---

## Security & Compliance

### Network Security

**Segmentation**:
- YARP: Public subnet (NLB/ALB)
- Orleans, Keycloak, NATS: Private subnet
- Databases: Private subnet (no internet access)

**Firewall Rules**:
- Ingress: Only HTTPS (443) from internet
- Egress: Restricted to required endpoints (AI services, etc.)
- Inter-service: mTLS via service mesh

### Compliance

**Data Residency**:
- EU tenants → Azure West Europe (GDPR compliance)
- US tenants → AWS us-east-1
- Enforced via Edge YARP routing

**Audit Logging**:
- All API requests logged to Cassandra
- Keycloak authentication events logged
- Kubernetes audit logs enabled

**Encryption**:
- At rest: Encrypted volumes (AWS KMS, Azure Key Vault, GCP KMS)
- In transit: TLS 1.3 everywhere
- Secrets: Kubernetes secrets with encryption at rest

**Certifications** (future):
- SOC 2 Type II
- ISO 27001
- HIPAA (if healthcare customers)

---

## Monitoring & Observability

### Metrics (Prometheus)

**Infrastructure Metrics**:
- CPU, memory, disk, network per node
- Kubernetes API server latency
- etcd performance

**Application Metrics**:
- Request rate, latency (p50, p95, p99)
- Error rate (4xx, 5xx)
- Orleans grain activations/deactivations
- NATS message throughput

**Database Metrics**:
- PostgreSQL: Connections, query latency, replication lag
- Cassandra: Read/write latency, compaction, disk usage

### Tracing (Jaeger/Tempo)

**Distributed Traces**:
- User request → Edge YARP → Regional YARP → Orleans → AI Service
- Trace context propagation via W3C Trace Context
- Sample rate: 1% in production, 100% in staging

### Logging (Loki/Elasticsearch)

**Centralized Logging**:
- All container logs shipped to Loki/Elasticsearch
- Structured JSON logs with correlation IDs
- Log retention: 30 days hot, 90 days warm, 1 year cold

### Dashboards (Grafana)

**Dashboards**:
- Platform Overview (global metrics)
- Per-Cloud Health (AWS, Azure, GCP)
- Orleans Cluster Status
- Database Performance
- AI Model Usage and Costs

### Alerting (Prometheus AlertManager)

**Critical Alerts** (PagerDuty):
- Service down (< 2 healthy replicas)
- Error rate > 5%
- Database unavailable
- Disk usage > 90%

**Warning Alerts** (Slack):
- p99 latency > 1s
- Memory usage > 80%
- Certificate expiring in < 7 days

---

## Summary

### Key Architectural Decisions

1. **Cloud-Agnostic**: Kubernetes + open-source stack (minimal cloud lock-in)
2. **Edge Routing**: YARP at edge for intelligent tenant routing
3. **Orleans for Agents**: Actor model simplifies distributed agent management
4. **PostgreSQL Consolidation**: Single DB for multiple use cases (MartenDB, pgvector, Orleans, Keycloak)
5. **Cassandra for Events**: Write-optimized for event sourcing at scale
6. **NATS for Messaging**: Lightweight, fast, Orleans-compatible
7. **Multi-Cloud**: AWS, Azure, GCP for resilience and compliance

### Deployment Complexity vs. Flexibility

**High Complexity**:
- Multi-cloud management (3 clusters to maintain)
- Cross-cloud networking (if enabled)
- Data replication and consistency

**High Flexibility**:
- Vendor independence (no cloud lock-in)
- Data residency compliance
- Cost optimization across clouds
- Disaster recovery across clouds

### Next Steps for Implementation

1. **Phase 1**: Single-cloud deployment (AWS or Azure)
2. **Phase 2**: Add second cloud for DR
3. **Phase 3**: Edge routing layer
4. **Phase 4**: Third cloud and global distribution
5. **Phase 5**: Advanced features (cross-cloud Orleans, multi-DC Cassandra)

### Technology Versions

- **.NET**: 8.0+
- **Kubernetes**: 1.28+
- **PostgreSQL**: 15+
- **Cassandra**: 4.1+
- **NATS**: 2.10+
- **Keycloak**: 23+
- **Orleans**: 8.0+
- **YARP**: 2.1+
