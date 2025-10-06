# C4 Model - Level 1: System Context Diagram

## Surge - System Context

### Overview
Surge is a distributed, multi-cloud solution designed to host and orchestrate AI agents at scale. It provides a resilient, cloud-agnostic infrastructure that enables tenants to deploy, manage, and interact with AI agents across multiple cloud providers.

### Diagram

```mermaid
C4Context
    title System Context Diagram - Surge

    Person(endUser, "End User", "Interacts with AI agents through web application")
    Person(developer, "Developer", "Builds and deploys AI agents to the platform")
    Person(admin, "Admin User", "Manages tenants, monitors platform health, and configures policies")

    System(surge, "Surge", "Distributed multi-cloud platform for hosting and orchestrating AI agents with event sourcing, multi-tenancy, and global routing")

    System_Ext(identityProvider, "External Identity Providers", "OAuth2/OIDC providers (Google, Microsoft, etc.)")
    System_Ext(aiModels, "Cloud AI Services", "AWS Bedrock/SageMaker, Azure OpenAI, GCP Vertex AI")
    System_Ext(monitoring, "External Monitoring", "Log aggregation, alerting, and analytics services")
    System_Ext(cicd, "CI/CD Pipeline", "GitHub Actions, Azure DevOps, GitLab CI")
    System_Ext(externalApi, "External APIs", "Third-party services and data sources")

    Rel(endUser, surge, "Uses web app, interacts with agents", "HTTPS/WebSocket")
    Rel(developer, surge, "Deploys agents, manages configurations", "HTTPS/CLI/SDK")
    Rel(admin, surge, "Manages platform, monitors health", "HTTPS/Dashboard")

    Rel(surge, identityProvider, "Authenticates users", "OAuth2/OIDC")
    Rel(surge, aiModels, "Invokes AI models", "HTTPS/gRPC")
    Rel(surge, monitoring, "Sends metrics, logs, traces", "OTLP/HTTPS")
    Rel(cicd, surge, "Deploys updates", "HTTPS/Kubernetes API")
    Rel(surge, externalApi, "Integrates with external services", "HTTPS")
```

### System Context Description

#### Surge (Core System)
Surge is a comprehensive solution for deploying and managing AI agents in a distributed, multi-cloud environment. Key capabilities include:

- **Multi-Tenancy**: Isolated environments for different organizations with tenant-specific routing
- **Global Distribution**: Edge-based routing to multiple data centers across AWS, Azure, and GCP
- **Event Sourcing**: Complete audit trail and state reconstruction using Cassandra for long-term storage
- **Actor Model**: Orleans-based distributed runtime for scalable agent execution
- **Cloud Agnostic**: Kubernetes-native deployment using open-source technologies
- **High Availability**: Automatic failover and geographic redundancy

#### External Actors

**End Users**
- Consumers of AI agent services through the Surge web application
- Interact with agents via conversational interfaces in the browser
- Receive real-time responses via HTTPS or WebSocket connections
- Access the platform at app.surge.io via modern web browsers

**Developers**
- Build custom AI agents using platform SDKs and APIs
- Deploy agents through CI/CD pipelines or CLI tools
- Configure agent behavior, prompts, and integrations
- Monitor agent performance and debug issues

**Admin Users**
- Platform operators responsible for tenant management
- Configure global routing policies and compliance rules
- Monitor platform health across all clouds and regions
- Manage resource allocation and cost optimization

#### External Systems

**External Identity Providers**
- Federated authentication via OAuth2/OIDC
- Supports enterprise SSO (Google Workspace, Microsoft Entra ID, Okta, etc.)
- Integrated with Keycloak for unified identity management

**Cloud AI Services**
- **AWS**: Bedrock (managed LLMs), SageMaker (custom models)
- **Azure**: Azure OpenAI Service (GPT-4, etc.)
- **GCP**: Vertex AI (PaLM, custom models)
- Provides model inference and fine-tuning capabilities

**External Monitoring**
- Centralized logging and observability platforms
- Integration with Datadog, Splunk, Elastic, or cloud-native solutions
- Receives OpenTelemetry metrics, logs, and distributed traces

**CI/CD Pipeline**
- Automated deployment of platform updates and agent code
- Kubernetes-native GitOps workflows (ArgoCD, Flux)
- Multi-cloud deployment orchestration

**External APIs**
- Third-party integrations (CRM, databases, APIs)
- Agent capabilities extension (e.g., retrieving customer data)
- OAuth-secured connections managed by platform

### Key Characteristics

#### Multi-Cloud Strategy
- **Data Residency**: Route tenants to specific clouds based on compliance requirements
- **Cost Optimization**: Leverage competitive pricing across providers
- **Vendor Independence**: Avoid lock-in with cloud-agnostic technology stack
- **Resilience**: Automatic failover between clouds during outages

#### Technology Principles
- **Open Source First**: Minimize vendor lock-in with PostgreSQL, NATS, Cassandra, Keycloak
- **Kubernetes Native**: All workloads containerized and orchestrated via K8s
- **.NET Ecosystem**: Unified runtime (ASP.NET Core, Orleans, YARP)
- **Event Sourcing**: Complete audit trail with Cassandra for long-term storage

#### Security & Compliance
- **Zero Trust**: Every request authenticated and authorized
- **Data Encryption**: In-transit (TLS 1.3) and at-rest encryption
- **GDPR/SOC2 Compliance**: Tenant data isolation and audit logging
- **Secret Management**: Kubernetes secrets with external secret operators

### Business Context

**Value Proposition**
- Accelerate AI agent development without infrastructure complexity
- Deploy globally with automatic scaling and high availability
- Maintain data sovereignty and regulatory compliance
- Reduce costs with multi-cloud optimization

**Target Customers**
- Enterprises building customer service automation
- SaaS platforms adding AI capabilities
- Digital agencies creating AI-powered solutions
- Regulated industries (finance, healthcare) requiring data residency

### Next Steps
- **Level 2**: Container diagram detailing internal architecture and technology choices
- **Level 3**: Component diagram showing detailed service decomposition
- **Deployment**: Multi-cloud deployment topology and infrastructure patterns
