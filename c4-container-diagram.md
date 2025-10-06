# C4 Model - Level 2: Container Diagram

## Surge - Container Architecture

### Overview
The Container diagram shows the high-level technology choices and how Surge is decomposed into containers (applications, data stores, microservices, etc.). Each container is a separately deployable/executable unit.

### Diagram

```mermaid
C4Container
    title Container Diagram - Surge

    Person(endUser, "End User", "Interacts with AI agents")
    Person(developer, "Developer", "Builds and deploys agents")
    Person(admin, "Admin", "Manages platform")

    Container_Boundary(frontend, "Frontend Layer") {
        Container(cdn, "CDN", "Cloudflare CDN", "Globally distributed CDN for static assets and React application")
        Container(webApp, "Web Application", "React Router, TypeScript", "SPA with client-side loaders, served from CDN")
    }

    Container_Boundary(edge, "Edge Layer") {
        Container(edgeYarp, "Edge YARP", ".NET, YARP", "Global edge proxy for geo-routing and tenant-based routing to data centers")
        Container(globalDns, "Global DNS Load Balancer", "Cloudflare/NS1", "DNS-based routing to nearest edge locations")
    }

    Container_Boundary(platform, "Surge - Regional Data Center") {
        Container(regionalYarp, "Regional API Gateway", ".NET, YARP", "Regional reverse proxy, rate limiting, request routing")
        Container(keycloak, "Identity Provider", "Keycloak", "Authentication, authorization, SSO, OAuth2/OIDC")

        Container(agentOrchestrator, "Agent Orchestration Service", "ASP.NET Core, Orleans", "Manages agent lifecycle, routing, and execution using actor model")
        Container(agentRuntime, "Agent Runtime Containers", "Docker, .NET", "Isolated execution environments for AI agents")

        ContainerDb(postgres, "PostgreSQL Database", "CloudNativePG", "Transactional data: MartenDB (documents), pgvector (embeddings), Orleans (clustering/state/reminders), Keycloak (users/roles)")
        ContainerDb(cassandra, "Event Store", "Cassandra, K8ssandra", "Long-term event sourcing storage, audit trails, event replay")

        Container(nats, "Message Queue/Streaming", "NATS", "Async messaging, event streaming, Orleans streaming provider")

        Container(consulEtcd, "Configuration Service", "Consul/etcd", "Distributed configuration, service discovery, feature flags")

        Container(prometheus, "Monitoring Stack", "Prometheus, Grafana, OpenTelemetry", "Metrics collection, visualization, distributed tracing")
    }

    System_Ext(aiServices, "Cloud AI Services", "AWS Bedrock, Azure OpenAI, GCP Vertex AI")
    System_Ext(externalIdp, "External Identity Providers", "Google, Microsoft, etc.")

    Rel(endUser, cdn, "Accesses web app", "HTTPS")
    Rel(cdn, webApp, "Serves SPA", "HTTPS")
    Rel(webApp, globalDns, "API requests", "HTTPS")
    Rel(globalDns, edgeYarp, "Routes to nearest edge", "HTTPS")
    Rel(edgeYarp, regionalYarp, "Routes to data center", "HTTPS")
    Rel(webApp, keycloak, "OAuth2 flow", "HTTPS")

    Rel(developer, regionalYarp, "Deploys agents, manages config", "HTTPS/gRPC")
    Rel(admin, regionalYarp, "Manages platform", "HTTPS")

    Rel(regionalYarp, keycloak, "Authenticates requests", "OAuth2/OIDC")
    Rel(regionalYarp, agentOrchestrator, "Routes requests", "HTTPS/gRPC")

    Rel(agentOrchestrator, agentRuntime, "Orchestrates agents", "Orleans Grain Calls")
    Rel(agentOrchestrator, postgres, "Reads/writes state", "SQL/ADO.NET")
    Rel(agentOrchestrator, cassandra, "Writes events", "CQL")
    Rel(agentOrchestrator, nats, "Publishes/subscribes", "NATS Protocol")
    Rel(agentOrchestrator, consulEtcd, "Reads configuration", "HTTP/gRPC")

    Rel(agentRuntime, aiServices, "Invokes models", "HTTPS/gRPC")
    Rel(agentRuntime, nats, "Publishes events", "NATS Protocol")

    Rel(keycloak, postgres, "Stores users/roles", "SQL")
    Rel(keycloak, externalIdp, "Federates auth", "OAuth2/OIDC")

    Rel(agentOrchestrator, prometheus, "Sends metrics/traces", "OTLP")
    Rel(regionalYarp, prometheus, "Sends metrics", "OTLP")

    UpdateLayoutConfig($c4ShapeInRow="3", $c4BoundaryInRow="1")
```

### Container Descriptions

#### Frontend Layer

**CDN (Content Delivery Network)**
- **Technology**: Cloudflare CDN (or multi-cloud: CloudFront, Azure CDN, Cloud CDN)
- **Purpose**: Globally distributed content delivery for the React application
- **Responsibilities**:
  - Serve static assets (HTML, JS, CSS, images)
  - Edge caching for ultra-low latency
  - DDoS protection and WAF
  - SSL/TLS termination
  - Geographic distribution (200+ PoPs worldwide)
  - Cache invalidation on new deployments
- **Origin**: Object storage (S3, Azure Blob, or GCS)
- **Domain**: app.surge.io

**Web Application (React Router SPA)**
- **Technology**: React 18+, React Router 7 (Framework Mode), TypeScript, Vite
- **Purpose**: User-facing single-page application for interacting with AI agents
- **Architecture**:
  - **Framework Mode**: Uses React Router's data loading patterns
  - **Client-Side Loaders Only**: No server-side rendering (SSR)
  - All data fetching happens in the browser via loaders
  - Static build deployed to CDN
- **Responsibilities**:
  - UI for chat interfaces, agent management, dashboards
  - Client-side routing (React Router)
  - Data fetching via loaders (calling YARP API Gateway)
  - OAuth2/OIDC authentication flow (PKCE)
  - WebSocket connections for real-time agent responses
  - State management (React Context, Zustand, or similar)
  - Form validation and error handling
- **Build Output**: Static files (index.html, bundled JS/CSS)
- **Deployment**: Uploaded to object storage, served via CDN
- **API Integration**:
  - Calls api.surge.io (YARP Gateway) from client-side loaders
  - JWT token management (stored in memory or httpOnly cookies)
- **Features**:
  - Agent conversation UI
  - Agent creation and configuration
  - Real-time streaming responses
  - Admin dashboard
  - Tenant management UI

#### Edge Layer

**Global DNS Load Balancer**
- **Technology**: Cloudflare, NS1, or Azure Traffic Manager
- **Purpose**: DNS-based geographic routing to nearest edge location
- **Responsibilities**:
  - Health-check aware routing
  - DDoS protection and WAF
  - SSL/TLS termination at edge
  - Anycast routing for low latency

**Edge YARP**
- **Technology**: .NET 8+, YARP (Yet Another Reverse Proxy)
- **Purpose**: Intelligent routing to regional data centers based on tenant and geo policies
- **Responsibilities**:
  - Tenant-based routing (data residency, compliance)
  - Geographic optimization (route to nearest/best data center)
  - Edge caching for static content
  - Request/response transformation
  - Circuit breaker patterns
- **Deployment**: Containerized on Kubernetes at edge locations (AWS Local Zones, Azure Edge Zones, GCP edge PoPs)
- **Configuration**: Dynamic routing rules from Consul/etcd

#### API & Gateway Layer

**Regional API Gateway (YARP)**
- **Technology**: .NET 8+, YARP
- **Purpose**: Regional reverse proxy and API gateway
- **Responsibilities**:
  - Request routing to backend services
  - Rate limiting and throttling
  - API versioning
  - Request/response logging
  - Health checks and circuit breakers
  - Header manipulation and transformation
- **Configuration**: JSON-based or dynamic via Consul/etcd
- **Scalability**: Horizontal scaling via Kubernetes HPA

#### Identity & Security

**Identity Provider (Keycloak)**
- **Technology**: Keycloak (Java-based, runs on JVM)
- **Purpose**: Centralized authentication and authorization
- **Responsibilities**:
  - User authentication (username/password, MFA)
  - OAuth2/OIDC provider
  - SSO and social login federation
  - Role-based access control (RBAC)
  - Token issuance (JWT)
  - Identity brokering with external IdPs
- **Storage**: PostgreSQL for users, roles, sessions, clients
- **Deployment**: Clustered for HA, stateless (session in DB)
- **Integration**: YARP validates tokens via OIDC discovery

#### Core Services

**Agent Orchestration Service**
- **Technology**: ASP.NET Core 8+, Microsoft Orleans
- **Purpose**: Core orchestration engine for AI agents using actor model
- **Responsibilities**:
  - Agent lifecycle management (create, start, stop, destroy)
  - Tenant isolation and routing
  - Load balancing and scheduling
  - State management via Orleans grains
  - Event sourcing coordination
  - Health monitoring and auto-recovery
- **Orleans Features**:
  - Virtual actors (grains) for each agent instance
  - Automatic grain placement and load balancing
  - Persistent state via PostgreSQL
  - Streaming via NATS
  - Distributed timers and reminders
  - Cluster membership via PostgreSQL
- **Deployment**: Stateless silos in Kubernetes, auto-scaling
- **APIs**: REST, gRPC, SignalR for real-time

**Agent Runtime Containers**
- **Technology**: Docker, .NET 8+ (or other runtimes)
- **Purpose**: Isolated execution environments for individual AI agents
- **Responsibilities**:
  - Execute agent logic and workflows
  - Invoke AI models (Bedrock, OpenAI, Vertex AI)
  - Process user requests and generate responses
  - Emit events to NATS for event sourcing
  - Vector search via pgvector
  - Plugin/tool execution
- **Isolation**: Kubernetes pods with resource limits (CPU, memory, network policies)
- **Scaling**: Horizontal pod autoscaling based on load

#### Data Layer

**PostgreSQL Database (CloudNativePG)**
- **Technology**: PostgreSQL 15+, CloudNativePG Operator
- **Purpose**: Multi-purpose relational database for operational data
- **Responsibilities**:
  - **MartenDB**: Document storage (JSON), projections, event sourcing snapshots
  - **pgvector**: Vector embeddings for semantic search and RAG
  - **Orleans**: Cluster membership, grain state persistence, reminders
  - **Keycloak**: User accounts, roles, clients, sessions
- **Features**:
  - ACID transactions
  - Full-text search
  - Point-in-time recovery
  - Streaming replication
  - Automatic backups
- **Deployment**: CloudNativePG operator manages HA, backups, failover
- **Scaling**: Read replicas for read-heavy workloads

**Event Store (Cassandra)**
- **Technology**: Apache Cassandra 4.x, K8ssandra Operator
- **Purpose**: Distributed, write-optimized event store for event sourcing
- **Responsibilities**:
  - Long-term event storage (append-only)
  - Audit trails and compliance logging
  - Event replay for debugging and analytics
  - Time-series data for agent interactions
- **Features**:
  - Linear scalability (add nodes for capacity)
  - Multi-datacenter replication
  - Tunable consistency
  - High write throughput
- **Schema**: Events partitioned by tenant_id, agent_id, time buckets
- **Deployment**: K8ssandra operator manages cluster, backups, repairs
- **Retention**: Configurable TTL for data lifecycle management

#### Messaging & Streaming

**Message Queue/Streaming (NATS)**
- **Technology**: NATS.io (JetStream enabled)
- **Purpose**: Lightweight, high-performance messaging and event streaming
- **Responsibilities**:
  - Async communication between services
  - Event streaming for Orleans
  - Pub/sub for agent-to-agent communication
  - Request/reply patterns
  - Work queue distribution
- **Features**:
  - At-least-once delivery (JetStream)
  - Stream persistence and replay
  - Subject-based routing
  - Clustering for HA
  - Low latency (<1ms)
- **Deployment**: NATS Operator on Kubernetes
- **Integration**: Orleans NATS streaming provider (nightly build)

#### Infrastructure Services

**Configuration Service (Consul/etcd)**
- **Technology**: HashiCorp Consul or etcd
- **Purpose**: Distributed configuration and service discovery
- **Responsibilities**:
  - Feature flags and dynamic configuration
  - Service registry and health checks
  - Key-value store for runtime config
  - Distributed locks
  - YARP routing configuration
- **Deployment**: Clustered for HA (3-5 nodes)
- **Integration**: ASP.NET Core configuration providers

**Monitoring Stack**
- **Technology**: Prometheus, Grafana, OpenTelemetry Collector
- **Purpose**: Observability and performance monitoring
- **Responsibilities**:
  - **Prometheus**: Metrics collection and storage (CPU, memory, request rates)
  - **Grafana**: Visualization dashboards
  - **OpenTelemetry**: Distributed tracing across services
  - Alerting (via Prometheus AlertManager)
- **Metrics**:
  - Request latency (p50, p95, p99)
  - Error rates and status codes
  - Agent execution time
  - Database query performance
  - Orleans grain activations/deactivations
- **Deployment**: Prometheus Operator on Kubernetes
- **Export**: Metrics forwarded to external systems (Datadog, etc.)

### Data Flow Patterns

#### Request Flow (End User → Agent)
1. User visits app.surge.io → CDN serves React SPA
2. React Router loader executes → API request to api.surge.io
3. Global DNS → Edge YARP (geo-routing)
4. Edge YARP → Regional YARP (tenant-based routing)
5. Regional YARP → Keycloak (JWT validation)
6. Regional YARP → Agent Orchestration Service (authenticated request)
7. Orchestration Service → Agent Runtime (via Orleans grain call)
8. Agent Runtime → Cloud AI Service (model inference)
9. Response flows back through chain → React app updates UI

#### Authentication Flow (OAuth2/OIDC with PKCE)
1. User clicks "Sign In" in React app
2. React app redirects to Keycloak (auth.surge.io)
3. User authenticates with Keycloak
4. Keycloak redirects back with authorization code
5. React app exchanges code for JWT (client-side PKCE)
6. JWT stored in memory or httpOnly cookie
7. All subsequent API calls include JWT in Authorization header

#### Event Sourcing Flow
1. Agent processes command → Generates event
2. Event → NATS (pub/sub notification)
3. Event → Cassandra (long-term storage, append-only)
4. Event → PostgreSQL (MartenDB snapshot/projection update)
5. Other services subscribe to NATS for real-time processing

#### State Management Flow
1. Orleans grain activates → Loads state from PostgreSQL
2. Grain processes requests (in-memory state)
3. Periodic state persistence → PostgreSQL
4. Grain deactivation → Final state save
5. Reminders/timers → PostgreSQL for durability

### Technology Choices Rationale

**Why YARP?**
- Native .NET integration with ASP.NET Core
- Configuration as code or JSON
- High performance (minimal overhead)
- Built-in load balancing and health checks
- Free and open-source

**Why Orleans?**
- Virtual actor model simplifies distributed systems
- Automatic grain placement and load balancing
- Built-in state persistence and timers
- .NET native, excellent performance
- Proven at scale (Halo, Xbox)

**Why PostgreSQL + CloudNativePG?**
- Single database for multiple use cases (MartenDB, pgvector, Orleans)
- Mature, ACID-compliant, reliable
- CloudNativePG automates operations (backups, failover)
- Excellent .NET support
- Cost-effective vs. managed cloud databases

**Why Cassandra?**
- Optimized for write-heavy workloads (event sourcing)
- Linear scalability for growing event volumes
- Multi-datacenter replication
- Tunable consistency
- Time-series optimized

**Why NATS?**
- Extremely lightweight and fast
- Simple deployment and operations
- Built-in clustering and persistence (JetStream)
- Orleans streaming provider support
- Cost-effective vs. Kafka

**Why Keycloak?**
- Feature-complete identity solution
- Standards-based (OAuth2, OIDC, SAML)
- Federation with external IdPs
- Admin UI and APIs
- Free and open-source

### Scalability Considerations

**Horizontal Scaling**
- All services are stateless (except databases)
- Kubernetes HPA based on CPU, memory, custom metrics
- Orleans silos auto-scale with grain placement
- YARP instances scale independently

**Database Scaling**
- PostgreSQL: Read replicas for read-heavy workloads
- Cassandra: Add nodes for capacity (linear scaling)
- Connection pooling in .NET services

**Global Distribution**
- Edge YARP at multiple geographic locations
- Regional data centers per cloud (AWS us-east-1, Azure East US, GCP us-central1)
- Cross-region replication for disaster recovery

### Security Architecture

**Defense in Depth**
- TLS 1.3 for all communication
- Network policies in Kubernetes
- Pod security policies (non-root, read-only filesystem)
- Secrets management (Kubernetes secrets + external operators)
- RBAC for Kubernetes and Keycloak

**Zero Trust**
- Every request authenticated (JWT from Keycloak)
- Service-to-service mTLS (Istio/Linkerd)
- Least privilege access to databases

### Next Steps
- **Level 3**: Component diagram breaking down Agent Orchestration Service
- **Deployment**: Multi-cloud deployment architecture and infrastructure patterns
