#!/bin/bash
set -e
set -o pipefail

echo "=== Tour Management - Deploy to Azure AKS ==="

# Project name
PROJECT_NAME="Tour_Management"
IMAGE_NAME=$(echo "$PROJECT_NAME" | tr '[:upper:]' '[:lower:]' | tr -cs 'a-z0-9' '-' | sed 's/^-*//;s/-*$//')
NAMESPACE="$IMAGE_NAME"

# Ask for Azure details
echo ""
read -p "Enter Azure resource group: " RESOURCE_GROUP
read -p "Enter AKS cluster name: " CLUSTER_NAME
read -p "Enter image URI (full path with registry and tag): " IMAGE_URI

# Configure kubectl for AKS
echo ""
echo "=== Configuring kubectl for AKS ==="
az aks get-credentials --resource-group "$RESOURCE_GROUP" --name "$CLUSTER_NAME" || { echo "Failed to configure kubectl for AKS"; exit 1; }

# Verify cluster connectivity
kubectl cluster-info || { echo "Failed to connect to AKS cluster"; exit 1; }
echo "Connected to AKS cluster"

# Ask for non-credential environment variables
echo ""
echo "=== Environment Variables ==="
echo "Enter values for environment variables (or press Enter to skip):"
read -p "Enter value for AZURE_STORAGE_ACCOUNT_URL (or press Enter to skip): " AZURE_STORAGE_ACCOUNT_URL
read -p "Enter value for BLOB_CONTAINER_NAME (or press Enter to skip): " BLOB_CONTAINER_NAME

# Ask for credentials (masked input)
echo ""
echo "=== Credentials (input will not be echoed) ==="
read -s -p "Enter DB_CONNECTION_STRING: " DB_CONNECTION_STRING
echo ""

# Apply namespace
echo ""
echo "=== Applying namespace ==="
kubectl apply -f kubernetes/namespace.yaml || { echo "Failed to apply namespace"; exit 1; }
echo "Namespace applied"

# Create secrets
echo ""
echo "=== Creating Kubernetes Secret ==="
kubectl create secret generic "$NAMESPACE-secrets" -n "$NAMESPACE" \
    --from-literal=DB_CONNECTION_STRING="$DB_CONNECTION_STRING" \
    --dry-run=client -o yaml | kubectl apply -f - || { echo "Failed to create secret"; exit 1; }
echo "Secret created"

# Deploy - replace placeholders in deployment.yaml using a temp copy
echo ""
echo "=== Deploying application ==="
TEMP_DEPLOY=$(mktemp)
cp kubernetes/deployment.yaml "$TEMP_DEPLOY"
sed -i.bak 's|{{IMAGE_URI}}|'"$IMAGE_URI"'|g' "$TEMP_DEPLOY"
sed -i.bak 's|{{NAMESPACE}}|'"$NAMESPACE"'|g' "$TEMP_DEPLOY"
sed -i.bak 's|{{AZURE_STORAGE_ACCOUNT_URL}}|'"$AZURE_STORAGE_ACCOUNT_URL"'|g' "$TEMP_DEPLOY"
sed -i.bak 's|{{BLOB_CONTAINER_NAME}}|'"$BLOB_CONTAINER_NAME"'|g' "$TEMP_DEPLOY"
rm -f "$TEMP_DEPLOY.bak"
kubectl apply -f "$TEMP_DEPLOY" || { echo "Failed to apply deployment"; rm -f "$TEMP_DEPLOY"; exit 1; }
rm -f "$TEMP_DEPLOY"
echo "Deployment applied"

# Apply service and ingress (replace namespace placeholder)
echo ""
echo "=== Applying service and ingress ==="
TEMP_SVC=$(mktemp)
cp kubernetes/service.yaml "$TEMP_SVC"
sed -i.bak 's|{{NAMESPACE}}|'"$NAMESPACE"'|g' "$TEMP_SVC"
rm -f "$TEMP_SVC.bak"
kubectl apply -f "$TEMP_SVC" || { echo "Failed to apply service"; rm -f "$TEMP_SVC"; exit 1; }
rm -f "$TEMP_SVC"

TEMP_ING=$(mktemp)
cp kubernetes/ingress.yaml "$TEMP_ING"
sed -i.bak 's|{{NAMESPACE}}|'"$NAMESPACE"'|g' "$TEMP_ING"
rm -f "$TEMP_ING.bak"
kubectl apply -f "$TEMP_ING" || { echo "Failed to apply ingress"; rm -f "$TEMP_ING"; exit 1; }
rm -f "$TEMP_ING"
echo "Service and ingress applied"

# Wait for deployment to be ready
echo ""
echo "=== Waiting for deployment rollout ==="
kubectl rollout status deployment/"$IMAGE_NAME" -n "$NAMESPACE" || { echo "Deployment rollout failed"; echo "Rollback instructions:"; echo "  kubectl rollout undo deployment/$IMAGE_NAME -n $NAMESPACE"; exit 1; }
echo "Deployment rollout completed successfully"

# Show resources
echo ""
echo "=== Pods ==="
kubectl get pods -n "$NAMESPACE"
echo ""
echo "=== Services ==="
kubectl get svc -n "$NAMESPACE"
echo ""
echo "=== Ingress ==="
kubectl get ingress -n "$NAMESPACE"

# Show application URL
echo ""
echo "=== Application URL ==="
echo "https://$NAMESPACE.example.com"

echo ""
echo "=== Deployment complete ==="
echo "To rollback: kubectl rollout undo deployment/$IMAGE_NAME -n $NAMESPACE"
