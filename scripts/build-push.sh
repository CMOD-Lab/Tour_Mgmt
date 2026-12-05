#!/bin/bash
set -e

echo "=== Tour Management - Build and Push ==="

# Project name
PROJECT_NAME="Tour_Management"
IMAGE_NAME=$(echo "$PROJECT_NAME" | tr '[:upper:]' '[:lower:]' | tr -cs 'a-z0-9' '-' | sed 's/^-*//;s/-*$//')

# Ask for registry choice
echo ""
echo "Choose registry:"
echo "1. Azure ACR (Azure Container Registry)"
echo "2. Docker Hub"
read -p "Enter choice (1 or 2): " REGISTRY_CHOICE

if [ "$REGISTRY_CHOICE" = "1" ]; then
  echo ""
  echo "=== Azure ACR Login ==="
  read -p "Enter ACR name: " ACR_NAME
  az acr login --name "$ACR_NAME"
  REGISTRY="$ACR_NAME.azurecr.io"
  echo "Logged in to Azure ACR: $REGISTRY"
elif [ "$REGISTRY_CHOICE" = "2" ]; then
  echo ""
  echo "=== Docker Hub Login ==="
  read -p "Enter Docker Hub username: " DOCKER_USERNAME
  read -s -p "Enter Docker Hub password: " DOCKER_PASSWORD
  echo ""
  echo "$DOCKER_PASSWORD" | docker login --username "$DOCKER_USERNAME" --password-stdin
  REGISTRY="docker.io"
  echo "Logged in to Docker Hub"
else
  echo "Invalid choice"
  exit 1
fi

# Ask for image tag
read -p "Enter IMAGE_TAG (leave empty for latest): " IMAGE_TAG
if [ -z "$IMAGE_TAG" ]; then
  IMAGE_TAG="latest"
fi

# Sanitize tag
IMAGE_TAG=$(echo "$IMAGE_TAG" | tr -cs 'a-z0-9-.' '-' | sed 's/^-*//;s/-*$//')

# Build full image name
FULL_IMAGE_NAME="$REGISTRY/$IMAGE_NAME:$IMAGE_TAG"
echo ""
echo "Image name: $FULL_IMAGE_NAME"

# Build the image
echo ""
echo "=== Building Docker image ==="
docker build -f Dockerfile -t "$FULL_IMAGE_NAME" .
echo "Docker build completed successfully"

# Push the image
echo ""
echo "=== Pushing Docker image ==="
docker push "$FULL_IMAGE_NAME"
echo "Docker push completed successfully"

echo ""
echo "=== Done ==="
echo "Image: $FULL_IMAGE_NAME"
