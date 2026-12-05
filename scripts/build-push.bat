@echo off
setlocal enabledelayedexpansion

echo === Tour Management - Build and Push ===

set PROJECT_NAME=Tour_Management
set IMAGE_NAME=%PROJECT_NAME%
for /f "usebackq tokens=*" %%i in (`powershell -Command "(('%PROJECT_NAME%' | ForEach-Object { $_ -creplace '[^a-z0-9]', '-' }) -replace '^-+|-+$', '')"`) do set IMAGE_NAME=%%i

echo.
echo Choose registry:
echo 1. Azure ACR (Azure Container Registry)
echo 2. Docker Hub
set /p REGISTRY_CHOICE="Enter choice (1 or 2): "

if "!REGISTRY_CHOICE!"=="1" (
    echo.
    echo === Azure ACR Login ===
    set /p ACR_NAME="Enter ACR name: "
    az acr login --name !ACR_NAME!
    if !ERRORLEVEL! neq 0 (
        echo ACR login failed
        exit /b 1
    )
    set REGISTRY=!ACR_NAME!.azurecr.io
    echo Logged in to Azure ACR: !REGISTRY!
) else if "!REGISTRY_CHOICE!"=="2" (
    echo.
    echo === Docker Hub Login ===
    set /p DOCKER_USERNAME="Enter Docker Hub username: "
    set /p DOCKER_PASSWORD="Enter Docker Hub password: "
    echo !DOCKER_PASSWORD! | docker login --username !DOCKER_USERNAME! --password-stdin
    if !ERRORLEVEL! neq 0 (
        echo Docker Hub login failed
        exit /b 1
    )
    set REGISTRY=docker.io
    echo Logged in to Docker Hub
) else (
    echo Invalid choice
    exit /b 1
)

set /p IMAGE_TAG="Enter IMAGE_TAG (leave empty for latest): "
if "!IMAGE_TAG!"=="" (
    set IMAGE_TAG=latest
)

set FULL_IMAGE_NAME=!REGISTRY!/!IMAGE_NAME!:!IMAGE_TAG!
echo.
echo Image name: !FULL_IMAGE_NAME!

echo.
echo === Building Docker image ===
docker build -f Dockerfile -t "!FULL_IMAGE_NAME!" .
if !ERRORLEVEL! neq 0 (
    echo Docker build failed
    exit /b 1
)
echo Docker build completed successfully

echo.
echo === Pushing Docker image ===
docker push "!FULL_IMAGE_NAME!"
if !ERRORLEVEL! neq 0 (
    echo Docker push failed
    exit /b 1
)
echo Docker push completed successfully

echo.
echo === Done ===
echo Image: !FULL_IMAGE_NAME!

endlocal
