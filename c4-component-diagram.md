# C4 Model - Level 3: Component Diagram

## Agent Orchestration Service - Component Architecture

### Overview
The Component diagram zooms into the Agent Orchestration Service container to show its internal components, their responsibilities, and how they interact. This service is the core of Surge, built on ASP.NET Core and Microsoft Orleans.

### Diagram

```mermaid
C4Component
    title Component Diagram - Agent Orchestration Service

    Person(user, "User/Developer", "Interacts with agents")
    Container(yarp, "YARP Gateway", "Routes requests")
    Container(keycloak, "Keycloak", "Auth provider")

    Container_Boundary(orchestrator, "Agent Orchestration Service") {
        Component(apiController, "API Controllers", "ASP.NET Core MVC", "REST/gRPC endpoints for agent management")
        Component(signalrHub, "SignalR Hub", "ASP.NET Core SignalR", "Real-time WebSocket connections for agent interactions")

        Component(authMiddleware, "Authentication Middleware", "ASP.NET Core", "JWT validation, claims extraction, tenant identification")

        Component(tenantRouter, "Tenant Routing Logic", "C#", "Routes requests to correct data center/cluster based on tenant configuration")

        Component(lifecycleManager, "Agent Lifecycle Manager", "Orleans Grains", "Creates, starts, stops, destroys agent grains")

        Component(loadBalancer, "Load Balancer & Scheduler", "Orleans Placement", "Distributes agent grains across silos, handles placement strategies")

        Component(agentGrains, "Agent Grains", "Orleans Virtual Actors", "Actor instances representing individual AI agents with isolated state")

        Component(stateManager, "State Management", "Orleans Persistence + MartenDB", "Manages grain state persistence, snapshots, and recovery")

        Component(eventSourcingHandler, "Event Sourcing Handler", "C#", "Captures events, writes to Cassandra, publishes to NATS")

        Component(healthMonitor, "Health Check Monitor", "ASP.NET Core Health Checks", "Monitors grain health, silo status, database connectivity")

        Component(telemetryCollector, "Telemetry Collector", "OpenTelemetry SDK", "Collects metrics, traces, and logs")

        Component(configProvider, "Configuration Provider", "C#", "Reads dynamic config from Consul/etcd, manages feature flags")
    }

    ContainerDb(postgres, "PostgreSQL", "State, clustering, config")
    ContainerDb(cassandra, "Cassandra", "Event store")
    Container(nats, "NATS", "Messaging/streaming")
    Container(consul, "Consul/etcd", "Configuration")
    Container(prometheus, "Prometheus", "Metrics")
    System_Ext(aiServices, "Cloud AI Services", "Model inference")

    Rel(user, yarp, "Sends request", "HTTPS/WebSocket")
    Rel(yarp, apiController, "Routes to API", "HTTPS")
    Rel(yarp, signalrHub, "Routes WebSocket", "WebSocket")

    Rel(apiController, authMiddleware, "Validates auth", "In-process")
    Rel(signalrHub, authMiddleware, "Validates auth", "In-process")
    Rel(authMiddleware, keycloak, "Validates JWT", "OIDC Discovery")

    Rel(apiController, tenantRouter, "Routes by tenant", "In-process")
    Rel(apiController, lifecycleManager, "Manages lifecycle", "Grain call")
    Rel(signalrHub, agentGrains, "Streams messages", "Grain call")

    Rel(lifecycleManager, agentGrains, "Activates/deactivates", "Orleans runtime")
    Rel(lifecycleManager, loadBalancer, "Requests placement", "Orleans runtime")

    Rel(loadBalancer, agentGrains, "Places grains", "Orleans silo")

    Rel(agentGrains, stateManager, "Reads/writes state", "Orleans persistence")
    Rel(agentGrains, eventSourcingHandler, "Emits events", "In-process")
    Rel(agentGrains, aiServices, "Invokes models", "HTTPS/gRPC")

    Rel(stateManager, postgres, "Persists state", "ADO.NET/Npgsql")

    Rel(eventSourcingHandler, cassandra, "Writes events", "CQL")
    Rel(eventSourcingHandler, nats, "Publishes events", "NATS protocol")

    Rel(healthMonitor, agentGrains, "Checks health", "Grain call")
    Rel(healthMonitor, postgres, "Checks connectivity", "SQL")
    Rel(healthMonitor, cassandra, "Checks connectivity", "CQL")

    Rel(telemetryCollector, prometheus, "Exports metrics", "OTLP")

    Rel(configProvider, consul, "Reads config", "HTTP API")
    Rel(tenantRouter, configProvider, "Gets tenant rules", "In-process")

    UpdateLayoutConfig($c4ShapeInRow="3", $c4BoundaryInRow="1")
```

### Component Descriptions

#### API & Communication Layer

**API Controllers**
- **Technology**: ASP.NET Core MVC/Minimal APIs
- **Purpose**: RESTful and gRPC endpoints for agent management
- **Responsibilities**:
  - Agent CRUD operations (create, read, update, delete)
  - Agent invocation (send message, get response)
  - Tenant management APIs
  - Health check endpoints
  - Metrics endpoints (Prometheus format)
- **Endpoints**:
  - `POST /api/agents` - Create new agent
  - `GET /api/agents/{id}` - Get agent details
  - `POST /api/agents/{id}/invoke` - Send message to agent
  - `DELETE /api/agents/{id}` - Delete agent
  - `GET /api/tenants/{id}/agents` - List tenant's agents
- **Patterns**: CQRS (commands via gRPC, queries via REST)

**SignalR Hub**
- **Technology**: ASP.NET Core SignalR
- **Purpose**: Real-time bidirectional communication with agents
- **Responsibilities**:
  - WebSocket connections for streaming agent responses
  - Server-to-client push notifications
  - Connection lifecycle management
  - Client authentication and authorization
  - Backpressure handling
- **Use Cases**:
  - Chatbot interfaces (streaming responses)
  - Real-time agent status updates
  - Multi-turn conversations
- **Scaling**: Redis backplane or Orleans-based backplane for multi-instance deployments

#### Security & Routing

**Authentication Middleware**
- **Technology**: ASP.NET Core Middleware, JWT Bearer Authentication
- **Purpose**: Request authentication and claims extraction
- **Responsibilities**:
  - Validate JWT tokens from Keycloak
  - Extract user claims (user_id, tenant_id, roles)
  - Reject unauthenticated/expired tokens
  - Set HttpContext.User principal
  - Rate limiting per tenant/user
- **Configuration**: OIDC discovery from Keycloak (`/.well-known/openid-configuration`)
- **Claims Required**: `sub` (user ID), `tenant_id`, `roles`, `scope`

**Tenant Routing Logic**
- **Technology**: Custom C# service
- **Purpose**: Route requests to correct Orleans cluster or data center
- **Responsibilities**:
  - Determine tenant's home data center (compliance, data residency)
  - Route cross-region requests if needed
  - Apply tenant-specific configurations
  - Enforce tenant isolation boundaries
- **Configuration**: Tenant routing rules from Consul/etcd
- **Example Rules**:
  - `tenant_eu_123` → EU data center (GDPR compliance)
  - `tenant_us_456` → US data center
  - Default: Route to nearest data center

#### Orleans Core Components

**Agent Lifecycle Manager**
- **Technology**: Orleans Grains (stateful/stateless)
- **Purpose**: Manage agent grain lifecycle
- **Responsibilities**:
  - Create new agent grains (via grain factory)
  - Initialize agent with configuration
  - Start/stop agent processing
  - Graceful shutdown and cleanup
  - Track active agents per tenant
  - Enforce tenant quotas (max agents)
- **Grain Type**: `AgentLifecycleGrain` (one per tenant)
- **State**: List of active agent IDs, tenant metadata
- **Operations**:
  - `CreateAgent(config)` → AgentId
  - `DeactivateAgent(agentId)`
  - `GetActiveAgents()` → List<AgentId>

**Load Balancer & Scheduler**
- **Technology**: Orleans Placement Strategies and Schedulers
- **Purpose**: Distribute agent grains across Orleans silos
- **Responsibilities**:
  - Grain placement decisions (which silo to activate grain on)
  - Load balancing based on CPU, memory, grain count
  - Affinity rules (e.g., keep related grains on same silo)
  - Handle silo failures (reactivate grains on healthy silos)
- **Placement Strategies**:
  - `HashBasedPlacement` (default, consistent hashing)
  - `ResourceOptimizedPlacement` (custom, CPU/memory aware)
  - `LocalPlacement` (for stateless workers)
- **Metrics**: Grain activations/deactivations, placement latency

**Agent Grains**
- **Technology**: Orleans Virtual Actors (stateful grains)
- **Purpose**: Actor instances representing individual AI agents
- **Responsibilities**:
  - Process user messages (invoke AI models)
  - Maintain conversation state and context
  - Execute agent-specific logic and workflows
  - Emit domain events for event sourcing
  - Handle retries and error recovery
  - Manage timers and reminders (scheduled tasks)
- **Grain Type**: `AgentGrain<TState>` (one grain per agent instance)
- **State**: Conversation history, agent configuration, metadata
- **Grain Interface**:
  ```csharp
  public interface IAgentGrain : IGrainWithGuidKey
  {
      Task<AgentResponse> ProcessMessage(AgentRequest request);
      Task<AgentState> GetState();
      Task UpdateConfiguration(AgentConfig config);
      Task ScheduleReminder(TimeSpan interval, string reminderName);
  }
  ```
- **Isolation**: Each grain is single-threaded (turn-based concurrency)
- **Lifecycle**: Auto-activated on first call, deactivated after idle timeout

**State Management**
- **Technology**: Orleans Grain Persistence, MartenDB
- **Purpose**: Persist and restore grain state
- **Responsibilities**:
  - Save grain state to PostgreSQL (via MartenDB)
  - Load state during grain activation
  - Handle state versioning and migration
  - Snapshot optimization (reduce event replay)
  - Transactional state updates
- **Storage Providers**:
  - `AdoNetGrainStorage` for Orleans state
  - `MartenDB` for document-based state (JSON)
  - `pgvector` for embeddings (conversation context)
- **Persistence Patterns**:
  - **Write-through**: State saved after each operation
  - **Write-behind**: Batched writes for performance
  - **Snapshot + Events**: Periodic snapshots + event replay
- **Schema**:
  ```sql
  -- Orleans state table
  CREATE TABLE agent_state (
      grain_id UUID PRIMARY KEY,
      grain_type VARCHAR(255),
      state_data JSONB,
      version INT,
      created_at TIMESTAMPTZ,
      updated_at TIMESTAMPTZ
  );

  -- MartenDB document table (auto-generated)
  CREATE TABLE mt_doc_agent_state (
      id UUID PRIMARY KEY,
      data JSONB,
      mt_version INT
  );
  ```

**Event Sourcing Handler**
- **Technology**: Custom C# service
- **Purpose**: Capture and persist domain events
- **Responsibilities**:
  - Receive events from agent grains
  - Write events to Cassandra (append-only)
  - Publish events to NATS for subscribers
  - Assign event IDs and timestamps
  - Handle write failures and retries
  - Event schema validation
- **Event Structure**:
  ```csharp
  public record AgentEvent(
      Guid EventId,
      Guid AgentId,
      Guid TenantId,
      string EventType,
      DateTime Timestamp,
      JsonDocument Payload,
      Dictionary<string, string> Metadata
  );
  ```
- **Cassandra Schema**:
  ```cql
  CREATE TABLE agent_events (
      tenant_id UUID,
      agent_id UUID,
      event_time TIMEUUID,
      event_id UUID,
      event_type TEXT,
      payload TEXT,  -- JSON
      metadata MAP<TEXT, TEXT>,
      PRIMARY KEY ((tenant_id, agent_id), event_time)
  ) WITH CLUSTERING ORDER BY (event_time DESC);
  ```
- **Event Types**:
  - `AgentCreated`, `AgentInvoked`, `MessageProcessed`, `ErrorOccurred`
- **NATS Topics**: `events.agents.{tenant_id}.{event_type}`

#### Infrastructure Components

**Health Check Monitor**
- **Technology**: ASP.NET Core Health Checks
- **Purpose**: Monitor service and dependency health
- **Responsibilities**:
  - Check PostgreSQL connectivity
  - Check Cassandra connectivity
  - Check NATS connectivity
  - Check Orleans silo status
  - Check grain activation health
  - Expose health endpoints for Kubernetes
- **Endpoints**:
  - `/health/live` - Liveness probe (is process alive?)
  - `/health/ready` - Readiness probe (can accept traffic?)
  - `/health/startup` - Startup probe (is initialization complete?)
- **Kubernetes Integration**:
  ```yaml
  livenessProbe:
    httpGet:
      path: /health/live
      port: 8080
    initialDelaySeconds: 30
    periodSeconds: 10

  readinessProbe:
    httpGet:
      path: /health/ready
      port: 8080
    initialDelaySeconds: 10
    periodSeconds: 5
  ```
- **Health Check Results**: JSON response with status of each dependency

**Telemetry Collector**
- **Technology**: OpenTelemetry .NET SDK
- **Purpose**: Collect and export observability data
- **Responsibilities**:
  - Collect metrics (request count, latency, error rate)
  - Collect distributed traces (request flow across services)
  - Collect logs (structured logging)
  - Export to Prometheus (metrics)
  - Export to Jaeger/Tempo (traces)
  - Export to Loki/Elasticsearch (logs)
- **Metrics Collected**:
  - `agent_requests_total` (counter)
  - `agent_request_duration_seconds` (histogram)
  - `agent_errors_total` (counter)
  - `orleans_grain_activations_total` (counter)
  - `postgres_query_duration_seconds` (histogram)
- **Traces**: Distributed tracing across YARP → API → Orleans → AI Service
- **Logging**: Structured JSON logs with correlation IDs

**Configuration Provider**
- **Technology**: ASP.NET Core Configuration + Consul/etcd client
- **Purpose**: Load dynamic configuration at runtime
- **Responsibilities**:
  - Load configuration from Consul/etcd
  - Watch for configuration changes (hot reload)
  - Provide feature flags
  - Tenant-specific configuration overrides
  - Secrets management (integration with Vault)
- **Configuration Sources**:
  - `appsettings.json` (defaults)
  - Environment variables (container config)
  - Consul/etcd (dynamic, shared across instances)
  - Kubernetes ConfigMaps/Secrets
- **Example Config Keys**:
  - `tenants/{tenant_id}/max_agents` → 100
  - `features/new_agent_api` → true
  - `ai_models/default_provider` → "azure_openai"
- **Hot Reload**: Configuration changes applied without restart

### Component Interactions

#### Agent Creation Flow
1. User → API Controller: `POST /api/agents`
2. API Controller → Auth Middleware: Validate JWT
3. API Controller → Tenant Router: Determine tenant's cluster
4. API Controller → Lifecycle Manager: `CreateAgent(config)`
5. Lifecycle Manager → Load Balancer: Request grain placement
6. Load Balancer → Agent Grain: Activate grain on silo
7. Agent Grain → State Manager: Initialize state
8. State Manager → PostgreSQL: Save initial state
9. Agent Grain → Event Sourcing Handler: Emit `AgentCreated` event
10. Event Sourcing Handler → Cassandra: Write event
11. Event Sourcing Handler → NATS: Publish event
12. API Controller → User: Return agent ID

#### Agent Invocation Flow (Streaming)
1. User → SignalR Hub: Connect WebSocket + `Invoke(agentId, message)`
2. SignalR Hub → Auth Middleware: Validate JWT
3. SignalR Hub → Agent Grain: `ProcessMessage(request)`
4. Agent Grain → State Manager: Load conversation history
5. Agent Grain → AI Service: Call LLM (streaming)
6. AI Service → Agent Grain: Stream response chunks
7. Agent Grain → SignalR Hub: Stream chunks to user
8. Agent Grain → Event Sourcing Handler: Emit `MessageProcessed` event
9. Event Sourcing Handler → Cassandra + NATS: Persist and publish
10. Agent Grain → State Manager: Update conversation history
11. State Manager → PostgreSQL: Save updated state

#### Health Check Flow
1. Kubernetes → Health Monitor: GET `/health/ready`
2. Health Monitor → PostgreSQL: `SELECT 1`
3. Health Monitor → Cassandra: `SELECT * FROM system.local`
4. Health Monitor → NATS: Ping
5. Health Monitor → Orleans: Check silo status
6. Health Monitor → Kubernetes: Return 200 OK or 503 Unavailable

### Scaling and Performance

**Concurrency Model**
- Orleans grains: Single-threaded, turn-based concurrency (no locks needed)
- API Controllers: Multi-threaded (async/await)
- SignalR Hubs: Per-connection isolation

**Caching**
- Agent configuration: In-memory cache with TTL
- Tenant routing rules: Cached from Consul with change notifications
- JWT validation: Token cache with expiration

**Performance Targets**
- Agent invocation latency: p99 < 500ms (excluding AI model time)
- Grain activation time: < 50ms
- State persistence: < 20ms
- Event write (Cassandra): < 10ms
- Health check response: < 100ms

### Error Handling

**Retry Policies**
- Database transient errors: Exponential backoff (3 retries)
- AI service timeouts: Circuit breaker pattern
- NATS publish failures: Retry queue

**Graceful Degradation**
- If Cassandra unavailable: Buffer events in-memory, warn user
- If AI service unavailable: Return error to user, retry later
- If NATS unavailable: Skip event publishing, log warning

**Monitoring Alerts**
- Error rate > 1%: Alert on-call engineer
- p99 latency > 1s: Warning
- Grain activation failures: Critical alert
- Database connection pool exhausted: Critical alert

### Security Considerations

**Grain Isolation**
- Each tenant's grains isolated (can't call grains of other tenants)
- Grain ID includes tenant_id for enforcement

**Authorization**
- API level: JWT claims checked in middleware
- Grain level: Tenant ID validated in grain methods

**Data Encryption**
- State at rest: PostgreSQL encrypted volumes
- Events at rest: Cassandra encrypted volumes
- In transit: TLS 1.3 for all connections

### Next Steps
- **Deployment Diagram**: Multi-cloud deployment architecture and infrastructure
