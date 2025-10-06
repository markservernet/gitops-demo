workspace "Surge" "Distributed multi-cloud platform for hosting and orchestrating AI agents at scale" {

    model {
        # People
        endUser = person "End User" "Interacts with AI agents through the Surge web application"
        developer = person "Developer" "Builds and deploys AI agents to the platform"
        admin = person "Admin User" "Manages tenants, monitors platform health, and configures policies"

        # External Systems
        externalIdp = softwareSystem "External Identity Providers" "OAuth2/OIDC providers (Google, Microsoft, etc.)" "External"
        cloudAI = softwareSystem "Cloud AI Services" "AWS Bedrock/SageMaker, Azure OpenAI, GCP Vertex AI" "External"
        externalMonitoring = softwareSystem "External Monitoring" "Log aggregation, alerting, and analytics services" "External"
        cicd = softwareSystem "CI/CD Pipeline" "GitHub Actions, Azure DevOps, GitLab CI" "External"
        externalApis = softwareSystem "External APIs" "Third-party services and data sources" "External"

        # Surge Software System
        surge = softwareSystem "Surge" "Distributed multi-cloud platform for hosting and orchestrating AI agents with event sourcing, multi-tenancy, and global routing" {

            # Frontend Layer
            cdn = container "CDN" "Cloudflare CDN" "Globally distributed CDN for static assets and React application" "CDN"
            webApp = container "Web Application" "React Router, TypeScript, Vite" "SPA with client-side loaders, served from CDN" "Web Browser"

            # Edge Layer
            globalDns = container "Global DNS Load Balancer" "Cloudflare/NS1" "DNS-based routing to nearest edge locations" "Infrastructure"
            edgeYarp = container "Edge YARP" ".NET, YARP" "Global edge proxy for geo-routing and tenant-based routing to data centers" "API Gateway"

            # Regional Data Center - API Gateway & Identity
            regionalYarp = container "Regional API Gateway" ".NET, YARP" "Regional reverse proxy, rate limiting, request routing" "API Gateway"
            keycloak = container "Identity Provider" "Keycloak" "Authentication, authorization, SSO, OAuth2/OIDC" "Identity"

            # Regional Data Center - Core Services
            agentOrchestrator = container "Agent Orchestration Service" "ASP.NET Core, Microsoft Orleans" "Manages agent lifecycle, routing, and execution using actor model" "Service" {
                # Components
                apiController = component "API Controllers" "ASP.NET Core MVC" "REST/gRPC endpoints for agent management"
                signalrHub = component "SignalR Hub" "ASP.NET Core SignalR" "Real-time WebSocket connections for agent interactions"
                authMiddleware = component "Authentication Middleware" "ASP.NET Core" "JWT validation, claims extraction, tenant identification"
                tenantRouter = component "Tenant Routing Logic" "C#" "Routes requests to correct data center/cluster based on tenant configuration"
                lifecycleManager = component "Agent Lifecycle Manager" "Orleans Grains" "Creates, starts, stops, destroys agent grains"
                loadBalancer = component "Load Balancer & Scheduler" "Orleans Placement" "Distributes agent grains across silos, handles placement strategies"
                agentGrains = component "Agent Grains" "Orleans Virtual Actors" "Actor instances representing individual AI agents with isolated state"
                stateManager = component "State Management" "Orleans Persistence + MartenDB" "Manages grain state persistence, snapshots, and recovery"
                eventSourcingHandler = component "Event Sourcing Handler" "C#" "Captures events, writes to Cassandra, publishes to NATS"
                healthMonitor = component "Health Check Monitor" "ASP.NET Core Health Checks" "Monitors grain health, silo status, database connectivity"
                telemetryCollector = component "Telemetry Collector" "OpenTelemetry SDK" "Collects metrics, traces, and logs"
                configProvider = component "Configuration Provider" "C#" "Reads dynamic config from Consul/etcd, manages feature flags"
            }

            agentRuntime = container "Agent Runtime Containers" "Docker, .NET" "Isolated execution environments for AI agents" "Container"

            # Regional Data Center - Data Layer
            postgres = container "PostgreSQL Database" "PostgreSQL 15+, CloudNativePG" "Transactional data: MartenDB (documents), pgvector (embeddings), Orleans (clustering/state/reminders), Keycloak (users/roles)" "Database"
            cassandra = container "Event Store" "Apache Cassandra 4.x, K8ssandra" "Long-term event sourcing storage, audit trails, event replay" "Database"

            # Regional Data Center - Messaging & Infrastructure
            nats = container "Message Queue/Streaming" "NATS JetStream" "Async messaging, event streaming, Orleans streaming provider" "Message Broker"
            consulEtcd = container "Configuration Service" "Consul/etcd" "Distributed configuration, service discovery, feature flags" "Infrastructure"
            prometheus = container "Monitoring Stack" "Prometheus, Grafana, OpenTelemetry" "Metrics collection, visualization, distributed tracing" "Monitoring"
        }

        # User Relationships
        endUser -> cdn "Accesses web app" "HTTPS"
        developer -> regionalYarp "Deploys agents, manages config" "HTTPS/gRPC"
        admin -> regionalYarp "Manages platform" "HTTPS"

        # Frontend Layer Relationships
        cdn -> webApp "Serves SPA" "HTTPS"
        webApp -> globalDns "API & Auth requests" "HTTPS"

        # Edge Layer Relationships
        globalDns -> edgeYarp "Routes to nearest edge" "HTTPS"
        edgeYarp -> regionalYarp "Routes API to data center" "HTTPS"
        edgeYarp -> keycloak "Routes Auth to Keycloak" "HTTPS"

        # API Gateway Relationships
        regionalYarp -> keycloak "Validates JWT tokens" "OAuth2/OIDC"
        regionalYarp -> agentOrchestrator "Routes requests" "HTTPS/gRPC"

        # Core Service Relationships
        agentOrchestrator -> agentRuntime "Orchestrates agents" "Orleans Grain Calls"
        agentOrchestrator -> postgres "Reads/writes state" "SQL/ADO.NET"
        agentOrchestrator -> cassandra "Writes events" "CQL"
        agentOrchestrator -> nats "Publishes/subscribes" "NATS Protocol"
        agentOrchestrator -> consulEtcd "Reads configuration" "HTTP/gRPC"

        agentRuntime -> cloudAI "Invokes models" "HTTPS/gRPC"
        agentRuntime -> nats "Publishes events" "NATS Protocol"

        # Data & Infrastructure Relationships
        keycloak -> postgres "Stores users/roles" "SQL"
        keycloak -> externalIdp "Federates auth" "OAuth2/OIDC"

        agentOrchestrator -> prometheus "Sends metrics/traces" "OTLP"
        regionalYarp -> prometheus "Sends metrics" "OTLP"

        # External System Relationships
        surge -> cloudAI "Invokes AI models" "HTTPS/gRPC"
        surge -> externalMonitoring "Sends metrics, logs, traces" "OTLP/HTTPS"
        surge -> externalApis "Integrates with external services" "HTTPS"
        cicd -> surge "Deploys updates" "HTTPS/Kubernetes API"

        # Component Relationships (Agent Orchestration Service)
        apiController -> authMiddleware "Validates auth" "In-process"
        signalrHub -> authMiddleware "Validates auth" "In-process"
        authMiddleware -> keycloak "Validates JWT" "OIDC Discovery"

        apiController -> tenantRouter "Routes by tenant" "In-process"
        apiController -> lifecycleManager "Manages lifecycle" "Grain call"
        signalrHub -> agentGrains "Streams messages" "Grain call"

        lifecycleManager -> agentGrains "Activates/deactivates" "Orleans runtime"
        lifecycleManager -> loadBalancer "Requests placement" "Orleans runtime"
        loadBalancer -> agentGrains "Places grains" "Orleans silo"

        agentGrains -> stateManager "Reads/writes state" "Orleans persistence"
        agentGrains -> eventSourcingHandler "Emits events" "In-process"
        agentGrains -> cloudAI "Invokes models" "HTTPS/gRPC"

        stateManager -> postgres "Persists state" "ADO.NET/Npgsql"

        eventSourcingHandler -> cassandra "Writes events" "CQL"
        eventSourcingHandler -> nats "Publishes events" "NATS protocol"

        healthMonitor -> agentGrains "Checks health" "Grain call"
        healthMonitor -> postgres "Checks connectivity" "SQL"
        healthMonitor -> cassandra "Checks connectivity" "CQL"

        telemetryCollector -> prometheus "Exports metrics" "OTLP"

        configProvider -> consulEtcd "Reads config" "HTTP API"
        tenantRouter -> configProvider "Gets tenant rules" "In-process"

        # Deployment Environment - Production
        deploymentEnvironment "Production" {

            # Global CDN
            deploymentNode "Cloudflare CDN" "" "Cloudflare" {
                deploymentNode "CDN PoPs" "" "200+ locations globally" {
                    cdnInstance = containerInstance cdn
                }
                deploymentNode "Object Storage" "" "S3/Azure Blob/GCS" {
                    webAppStatic = containerInstance webApp
                }
            }

            # AWS Deployment
            deploymentNode "AWS" "" "Amazon Web Services" {
                deploymentNode "us-east-1" "" "AWS Region" {
                    deploymentNode "EKS Cluster" "" "Kubernetes 1.28+" {
                        deploymentNode "YARP Pods" "" "c6i.2xlarge" {
                            awsYarpInstance1 = containerInstance regionalYarp
                            awsEdgeYarpInstance = containerInstance edgeYarp
                        }
                        deploymentNode "Orleans Silos" "" "c6i.2xlarge" {
                            awsOrleansInstance1 = containerInstance agentOrchestrator
                            awsAgentRuntimeInstance = containerInstance agentRuntime
                        }
                        deploymentNode "Keycloak Pods" "" "r6i.2xlarge" {
                            awsKeycloakInstance = containerInstance keycloak
                        }
                        deploymentNode "NATS Pods" "" "r6i.2xlarge" {
                            awsNatsInstance = containerInstance nats
                        }
                        deploymentNode "PostgreSQL Pods" "" "CloudNativePG Operator" {
                            awsPostgresInstance = containerInstance postgres
                        }
                        deploymentNode "Cassandra Pods" "" "K8ssandra Operator" {
                            awsCassandraInstance = containerInstance cassandra
                        }
                        deploymentNode "Infrastructure Pods" "" "t3.medium" {
                            awsConsulInstance = containerInstance consulEtcd
                            awsPrometheusInstance = containerInstance prometheus
                        }
                    }
                    deploymentNode "AWS Services" "" "Managed Services" {
                        awsBedrock = infrastructureNode "AWS Bedrock" "Managed LLM APIs"
                        awsSageMaker = infrastructureNode "SageMaker" "Custom models"
                    }
                }
            }

            # Azure Deployment
            deploymentNode "Azure" "" "Microsoft Azure" {
                deploymentNode "East US" "" "Azure Region" {
                    deploymentNode "AKS Cluster" "" "Kubernetes 1.28+" {
                        deploymentNode "YARP Pods" "" "Standard_F8s_v2" {
                            azureYarpInstance1 = containerInstance regionalYarp
                            azureEdgeYarpInstance = containerInstance edgeYarp
                        }
                        deploymentNode "Orleans Silos" "" "Standard_F8s_v2" {
                            azureOrleansInstance1 = containerInstance agentOrchestrator
                            azureAgentRuntimeInstance = containerInstance agentRuntime
                        }
                        deploymentNode "Keycloak Pods" "" "Standard_E8s_v5" {
                            azureKeycloakInstance = containerInstance keycloak
                        }
                        deploymentNode "NATS Pods" "" "Standard_E8s_v5" {
                            azureNatsInstance = containerInstance nats
                        }
                        deploymentNode "PostgreSQL Pods" "" "CloudNativePG Operator" {
                            azurePostgresInstance = containerInstance postgres
                        }
                        deploymentNode "Cassandra Pods" "" "K8ssandra Operator" {
                            azureCassandraInstance = containerInstance cassandra
                        }
                        deploymentNode "Infrastructure Pods" "" "Standard_D4s_v5" {
                            azureConsulInstance = containerInstance consulEtcd
                            azurePrometheusInstance = containerInstance prometheus
                        }
                    }
                    deploymentNode "Azure Services" "" "Managed Services" {
                        azureOpenAI = infrastructureNode "Azure OpenAI" "GPT-4, embeddings"
                    }
                }
            }

            # GCP Deployment
            deploymentNode "GCP" "" "Google Cloud Platform" {
                deploymentNode "us-central1" "" "GCP Region" {
                    deploymentNode "GKE Cluster" "" "Kubernetes 1.28+" {
                        deploymentNode "YARP Pods" "" "n2-standard-8" {
                            gcpYarpInstance1 = containerInstance regionalYarp
                            gcpEdgeYarpInstance = containerInstance edgeYarp
                        }
                        deploymentNode "Orleans Silos" "" "n2-standard-8" {
                            gcpOrleansInstance1 = containerInstance agentOrchestrator
                            gcpAgentRuntimeInstance = containerInstance agentRuntime
                        }
                        deploymentNode "Keycloak Pods" "" "n2-highmem-8" {
                            gcpKeycloakInstance = containerInstance keycloak
                        }
                        deploymentNode "NATS Pods" "" "n2-highmem-8" {
                            gcpNatsInstance = containerInstance nats
                        }
                        deploymentNode "PostgreSQL Pods" "" "CloudNativePG Operator" {
                            gcpPostgresInstance = containerInstance postgres
                        }
                        deploymentNode "Cassandra Pods" "" "K8ssandra Operator" {
                            gcpCassandraInstance = containerInstance cassandra
                        }
                        deploymentNode "Infrastructure Pods" "" "n2-standard-4" {
                            gcpConsulInstance = containerInstance consulEtcd
                            gcpPrometheusInstance = containerInstance prometheus
                        }
                    }
                    deploymentNode "GCP Services" "" "Managed Services" {
                        vertexAI = infrastructureNode "Vertex AI" "PaLM 2, Gemini"
                    }
                }
            }
        }
    }

    views {
        # System Context View
        systemContext surge "SystemContext" "System context diagram for Surge platform" {
            include *
            autoLayout
        }

        # Container View
        container surge "Containers" "Container diagram for Surge platform" {
            include *
            autoLayout
        }

        # Component View - Agent Orchestration Service
        component agentOrchestrator "Components" "Component diagram for Agent Orchestration Service" {
            include *
            autoLayout
        }

        # Deployment Views
        deployment surge "Production" "AWS-Deployment" "AWS deployment architecture" {
            include *
            animation {
                awsYarpInstance1
                awsOrleansInstance1
                awsPostgresInstance
                awsCassandraInstance
                awsNatsInstance
                awsKeycloakInstance
            }
            autoLayout
        }

        deployment surge "Production" "Azure-Deployment" "Azure deployment architecture" {
            include *
            animation {
                azureYarpInstance1
                azureOrleansInstance1
                azurePostgresInstance
                azureCassandraInstance
                azureNatsInstance
                azureKeycloakInstance
            }
            autoLayout
        }

        deployment surge "Production" "GCP-Deployment" "GCP deployment architecture" {
            include *
            animation {
                gcpYarpInstance1
                gcpOrleansInstance1
                gcpPostgresInstance
                gcpCassandraInstance
                gcpNatsInstance
                gcpKeycloakInstance
            }
            autoLayout
        }

        deployment surge "Production" "MultiCloud-Deployment" "Multi-cloud deployment overview" {
            include *
            autoLayout
        }

        # Styling
        styles {
            # Element styles
            element "Person" {
                shape person
                background #08427b
                color #ffffff
            }
            element "External" {
                background #999999
                color #ffffff
            }
            element "CDN" {
                shape pipe
                background #facc2e
                color #000000
            }
            element "Web Browser" {
                shape WebBrowser
                background #438dd5
                color #ffffff
            }
            element "API Gateway" {
                background #1168bd
                color #ffffff
            }
            element "Service" {
                background #438dd5
                color #ffffff
            }
            element "Container" {
                background #85bbf0
                color #000000
            }
            element "Database" {
                shape cylinder
                background #ff6b6b
                color #ffffff
            }
            element "Message Broker" {
                shape pipe
                background #f9ca24
                color #000000
            }
            element "Identity" {
                background #6c5ce7
                color #ffffff
            }
            element "Infrastructure" {
                background #95a5a6
                color #ffffff
            }
            element "Monitoring" {
                background #00b894
                color #ffffff
            }

            # Relationship styles
            relationship "Relationship" {
                thickness 2
                color #707070
                fontSize 24
            }
        }

        # Themes
        theme default
    }

    configuration {
        scope softwaresystem
    }
}
