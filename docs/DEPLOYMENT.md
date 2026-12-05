# Tour Management - Deployment Guide

## Overview

Tour Management is an ASP.NET Web Forms application targeting .NET Framework 4.7.2. It is containerized as a Windows container and deployed to Azure Kubernetes Service (AKS) on a Windows node pool.

## Prerequisites

- **Azure CLI** (`az`) — for ACR login, AKS cluster management, and kubectl configuration
- **kubectl** — for interacting with the AKS cluster
- **Docker Desktop** (with Windows container support) — for building and pushing container images
- **An Azure subscription** with permissions to create AKS clusters, ACR instances, and Key Vaults
- **.NET Framework 4.7.2 SDK** (on Windows) — for local development builds

## System Requirements

- **Base image**: `mcr.microsoft.com/dotnet/framework/aspnet:4.7.2-windowsservercore-ltsc2019`
- **Windows Server**: LTSC 2019 (host OS must match the container base image version)
- **AKS Windows node pool**: Required for Windows containers
- **Azure CNI networking**: Required for AKS Windows node pools (kubenet is not supported)

## Local Setup with Docker Compose

1. Set the required environment variables:
   ```bash
   export DB_CONNECTION_STRING="Server=your-sql-server;Database=tourdb;User Id=your-user;Password=your-password;"
   export AZURE_STORAGE_ACCOUNT_URL="https://yourstorageaccount.blob.core.windows.net"
   export BLOB_CONTAINER_NAME="uploads"
   ```
2. Build and run locally:
   ```bash
   docker-compose build
   docker-compose up
   ```
3. The application will be available at `http://localhost:80`

## Building and Pushing the Container Image

### Azure ACR (Recommended)

```bash
# Run the build-push script
./scripts/build-push.sh
# Choose option 1 (Azure ACR) and enter your ACR name
```

### Docker Hub

```bash
./scripts/build-push.sh
# Choose option 2 (Docker Hub) and enter your credentials
```

### Manual Build

```bash
docker build -f Dockerfile -t <registry>/tour-management:<tag> .
docker push <registry>/tour-management:<tag>
```

### Windows Notes

- The build must run on a Windows host or in an Azure CI pipeline with a Windows agent.
- The Dockerfile uses `mcr.microsoft.com/dotnet/framework/sdk:4.7.2-windowsservercore-ltsc2019` for the build stage and `mcr.microsoft.com/dotnet/framework/aspnet:4.7.2-windowsservercore-ltsc2019` for the runtime stage.
- Windows container images are large (3–5 GB); use ACR Tasks (`az acr build`) for cloud-based builds to avoid slow local uploads.

## Deploying to Azure AKS

### 1. Create an AKS Cluster with a Windows Node Pool

```bash
# Create a resource group
az group create --name myResourceGroup --location eastus

# Create an AKS cluster with Azure CNI networking
az aks create \
  --resource-group myResourceGroup \
  --name myAKSCluster \
  --network-plugin azure \
  --generate-ssh-keys

# Add a Windows node pool
az aks nodepool add \
  --resource-group myResourceGroup \
  --cluster-name myAKSCluster \
  --name npwin \
  --os-type Windows \
  --os-disk-size 256 \
  --node-vm-size Standard_D4s_v3 \
  --node-count 2
```

### 2. Create an Azure Container Registry (ACR)

```bash
az acr create \
  --resource-group myResourceGroup \
  --name myACR \
  --sku Basic

# Attach ACR to AKS
az aks update \
  --resource-group myResourceGroup \
  --name myAKSCluster \
  --attach-acr myACR
```

### 3. Configure kubectl

```bash
az aks get-credentials --resource-group myResourceGroup --name myAKSCluster
```

### 4. Deploy the Application

```bash
# Run the deploy script
./scripts/deploy-image.sh
```

The script will prompt you for:
- Azure resource group name
- AKS cluster name
- Image URI (full path with registry and tag, e.g., `myacr.azurecr.io/tour-management:latest`)
- `AZURE_STORAGE_ACCOUNT_URL` (storage account URL for blob uploads)
- `BLOB_CONTAINER_NAME` (blob container name, e.g., `uploads`)
- `DB_CONNECTION_STRING` (database connection string, input will not be echoed)

The script will:
1. Configure kubectl for your AKS cluster
2. Create the `tour-management` namespace
3. Create a Kubernetes Secret (`tour-management-secrets`) with the `DB_CONNECTION_STRING`
4. Deploy the application with the provided image URI and environment variables
5. Apply the Service and Ingress resources
6. Wait for the deployment rollout to complete
7. Display pod, service, and ingress status

### 5. Verify the Deployment

```bash
kubectl get pods -n tour-management
kubectl get svc -n tour-management
kubectl get ingress -n tour-management -o wide
```

## Kubernetes Manifests

### Namespace (`kubernetes/namespace.yaml`)

Creates the `tour-management` namespace.

### Deployment (`kubernetes/deployment.yaml`)

- **Replicas**: 2
- **Node selector**: `kubernetes.io/os: windows` (targets Windows node pool)
- **Container port**: 80 (IIS default)
- **Environment variables**:
  - `ASPNET_ENV`: `Production`
  - `DB_CONNECTION_STRING`: from Kubernetes Secret (`tour-management-secrets`)
  - `AZURE_STORAGE_ACCOUNT_URL`: from deploy script input
  - `BLOB_CONTAINER_NAME`: from deploy script input
- **Resources**:
  - Requests: 250m CPU, 512Mi memory
  - Limits: 500m CPU, 1Gi memory
- **Liveness probe**: HTTP GET to `/Health.ashx` on port 80
- **Readiness probe**: HTTP GET to `/Health.ashx` on port 80

### Service (`kubernetes/service.yaml`)

- **Type**: ClusterIP
- **Port**: 80 (container port 80)

### Ingress (`kubernetes/ingress.yaml`)

- **Annotations**: Azure Application Gateway Ingress Controller (`kubernetes.io/ingress.class: azure/application-gateway`)
- **Host**: `tour-management.example.com`
- **Path**: `/` (Prefix)
- **Backend**: `tour-management-service` on port 80

## Configuration Management

### Environment Variables

| Variable | Description | Source |
|---|---|---|
| `DB_CONNECTION_STRING` | SQL Server connection string (contains credentials) | Kubernetes Secret |
| `AZURE_STORAGE_ACCOUNT_URL` | Azure Storage account URL for blob uploads | Deploy script input |
| `BLOB_CONTAINER_NAME` | Azure Blob Storage container name | Deploy script input (default: `uploads`) |
| `ASPNET_ENV` | ASP.NET environment (set to `Production`) | Deployment manifest |

### Secrets

The `DB_CONNECTION_STRING` is stored as a Kubernetes Secret (`tour-management-secrets`). It is created by the deploy script using `kubectl create secret generic` with `--from-literal`.

### Web.config

The `Web.config` connection string is emptied (set to `""`) because the application reads the connection string from the `DB_CONNECTION_STRING` environment variable at runtime. The `compilation debug` attribute is set to `false` for production.

## Security Considerations

- **Non-root user**: Windows containers run as the default IIS worker process identity, not as Administrator.
- **HTTPS redirection**: Configure the Application Gateway ingress with TLS/SSL termination. The application should enforce HTTPS via the `requireSSL` attribute on cookies and HSTS headers.
- **Security headers**: Add `X-Content-Type-Options`, `X-Frame-Options`, and `Content-Security-Policy` headers via IIS configuration or Application Gateway WAF policy.
- **Authentication and authorization**: The application uses SQL Server authentication via the connection string. Consider migrating to Azure AD authentication for the database.
- **CORS**: Configure CORS policies in IIS if the application serves API endpoints consumed by other origins.
- **Data protection**: The application uses SQL Server for data storage. Ensure the database is backed up regularly and access is restricted via firewall rules.
- **Secrets**: All credentials (database connection strings) are stored in Kubernetes Secrets, never in the container image or source code.

## .NET Notes

### Runtime Settings

- **Target framework**: .NET Framework 4.7.2
- **Runtime image**: `mcr.microsoft.com/dotnet/framework/aspnet:4.7.2-windowsservercore-ltsc2019`
- **Build image**: `mcr.microsoft.com/dotnet/framework/sdk:4.7.2-windowsservercore-ltsc2019`
- **Debug symbols**: Disabled (`<DebugSymbols>false</DebugSymbols>`) in both Debug and Release configurations to reduce image size
- **Compilation debug**: Set to `false` in `Web.config` for production

### IIS Configuration

- The application runs on IIS within the Windows container
- The default IIS port is 80
- The `Health.ashx` handler is accessible at `/Health.ashx`
- Static files (images, CSS) are served from the `inetpub/wwwroot` directory

### Database

- The application uses SQL Server (LocalDB in development)
- In production, the database connection string is provided via the `DB_CONNECTION_STRING` environment variable
- The `App_Data/tourdb.mdf` file is excluded from the container image
- Uploaded tour images are stored in Azure Blob Storage, not the local filesystem

### File Uploads

- Tour images are uploaded to Azure Blob Storage using the Azure SDK (`Azure.Storage.Blobs` and `Azure.Identity`)
- Authentication uses `DefaultAzureCredential`, which supports AKS Workload Identity
- The storage account URL is provided via the `AZURE_STORAGE_ACCOUNT_URL` environment variable
- The blob container name is provided via the `BLOB_CONTAINER_NAME` environment variable (default: `uploads`)

### Health Check

- A `Health.ashx` generic HTTP handler provides a `/Health.ashx` endpoint
- Returns JSON: `{"status":"Healthy","timestamp":"<UTC timestamp>"}`
- Used by Kubernetes liveness and readiness probes

## Troubleshooting

### Pod Failures

- **Windows node pool not found**: Ensure the AKS cluster has a Windows node pool. Create one with `az aks nodepool add --os-type Windows`.
- **Image pull errors**: Ensure ACR is attached to AKS with `az aks update --attach-acr <acr-name>`.
- **Pod stuck in ContainerCreating**: Check Windows node OS version matches the container base image (LTSC 2019).

### Service Issues

- **Service not reachable**: Verify the service selector matches the deployment labels (`app: tour-management`).
- **Port mismatch**: Ensure the service port (80) matches the container port (80).

### Ingress Problems

- **Ingress not assigned an IP**: Ensure the Application Gateway Ingress Controller is installed on the AKS cluster.
- **Host name not resolving**: Update your DNS to point `tour-management.example.com` to the Application Gateway's IP address.

## Scaling and Management

### Horizontal Pod Autoscaler (HPA)

```bash
kubectl autoscale deployment tour-management \
  --cpu-percent=70 \
  --min=2 \
  --max=10 \
  -n tour-management
```

### Rolling Updates

```bash
# Update the image
kubectl set image deployment/tour-management \
  tour-management=<new-image-uri> \
  -n tour-management

# Check rollout status
kubectl rollout status deployment/tour-management -n tour-management

# Rollback if needed
kubectl rollout undo deployment/tour-management -n tour-management
```

### Rollback

```bash
kubectl rollout undo deployment/tour-management -n tour-management
```

## Windows Container Limitations on AKS

- Windows containers can only run on Windows node pools
- AKS Windows node pools require Azure CNI networking (not kubenet)
- Windows node pools have higher resource overhead than Linux
- Not all AKS features are supported on Windows node pools (e.g., certain CNI plugins, node auto-provisioning)
- Windows container images are significantly larger than Linux images
- The host OS version must match the container base image version
