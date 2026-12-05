@echo off
setlocal enabledelayedexpansion

echo === Tour Management - Deploy to Azure AKS ===

set PROJECT_NAME=Tour_Management
set IMAGE_NAME=%PROJECT_NAME%
for /f "usebackq tokens=*" %%i in (`powershell -Command "(('%PROJECT_NAME%' | ForEach-Object { $_ -creplace '[^a-z0-9]', '-' }) -replace '^-+|-+$', '')"`) do set IMAGE_NAME=%%i
set NAMESPACE=!IMAGE_NAME!

echo.
set /p RESOURCE_GROUP="Enter Azure resource group: "
set /p CLUSTER_NAME="Enter AKS cluster name: "
set /p IMAGE_URI="Enter image URI (full path with registry and tag): "

echo.
echo === Configuring kubectl for AKS ===
az aks get-credentials --resource-group "!RESOURCE_GROUP!" --name "!CLUSTER_NAME!"
if !ERRORLEVEL! neq 0 (
    echo Failed to configure kubectl for AKS
    exit /b 1
)

kubectl cluster-info
if !ERRORLEVEL! neq 0 (
    echo Failed to connect to AKS cluster
    exit /b 1
)
echo Connected to AKS cluster

echo.
echo === Environment Variables ===
echo Enter values for environment variables (or press Enter to skip):
set /p AZURE_STORAGE_ACCOUNT_URL="Enter value for AZURE_STORAGE_ACCOUNT_URL (or press Enter to skip): "
set /p BLOB_CONTAINER_NAME="Enter value for BLOB_CONTAINER_NAME (or press Enter to skip): "

echo.
echo === Credentials (input will not be echoed) ===
set /p DB_CONNECTION_STRING="Enter DB_CONNECTION_STRING: "
echo.

echo.
echo === Applying namespace ===
kubectl apply -f kubernetes\namespace.yaml
if !ERRORLEVEL! neq 0 (
    echo Failed to apply namespace
    exit /b 1
)
echo Namespace applied

echo.
echo === Creating Kubernetes Secret ===
kubectl create secret generic "!NAMESPACE!-secrets" -n "!NAMESPACE!" --from-literal=DB_CONNECTION_STRING="!DB_CONNECTION_STRING!" --dry-run=client -o yaml | kubectl apply -f -
if !ERRORLEVEL! neq 0 (
    echo Failed to create secret
    exit /b 1
)
echo Secret created

echo.
echo === Deploying application ===
set TEMP_DEPLOY=%TEMP%\deploy_%RANDOM%.yaml
copy kubernetes\deployment.yaml "!TEMP_DEPLOY!" >nul
powershell -Command "(gc '!TEMP_DEPLOY!') -replace '{{IMAGE_URI}}', '!IMAGE_URI!' | Out-File -encoding ASCII '!TEMP_DEPLOY!'"
powershell -Command "(gc '!TEMP_DEPLOY!') -replace '{{NAMESPACE}}', '!NAMESPACE!' | Out-File -encoding ASCII '!TEMP_DEPLOY!'"
powershell -Command "(gc '!TEMP_DEPLOY!') -replace '{{AZURE_STORAGE_ACCOUNT_URL}}', '!AZURE_STORAGE_ACCOUNT_URL!' | Out-File -encoding ASCII '!TEMP_DEPLOY!'"
powershell -Command "(gc '!TEMP_DEPLOY!') -replace '{{BLOB_CONTAINER_NAME}}', '!BLOB_CONTAINER_NAME!' | Out-File -encoding ASCII '!TEMP_DEPLOY!'"
kubectl apply -f "!TEMP_DEPLOY!"
if !ERRORLEVEL! neq 0 (
    echo Failed to apply deployment
    del "!TEMP_DEPLOY!"
    exit /b 1
)
del "!TEMP_DEPLOY!"
echo Deployment applied

echo.
echo === Applying service and ingress ===
set TEMP_SVC=%TEMP%\svc_%RANDOM%.yaml
copy kubernetes\service.yaml "!TEMP_SVC!" >nul
powershell -Command "(gc '!TEMP_SVC!') -replace '{{NAMESPACE}}', '!NAMESPACE!' | Out-File -encoding ASCII '!TEMP_SVC!'"
kubectl apply -f "!TEMP_SVC!"
if !ERRORLEVEL! neq 0 (
    echo Failed to apply service
    del "!TEMP_SVC!"
    exit /b 1
)
del "!TEMP_SVC!"

set TEMP_ING=%TEMP%\ing_%RANDOM%.yaml
copy kubernetes\ingress.yaml "!TEMP_ING!" >nul
powershell -Command "(gc '!TEMP_ING!') -replace '{{NAMESPACE}}', '!NAMESPACE!' | Out-File -encoding ASCII '!TEMP_ING!'"
kubectl apply -f "!TEMP_ING!"
if !ERRORLEVEL! neq 0 (
    echo Failed to apply ingress
    del "!TEMP_ING!"
    exit /b 1
)
del "!TEMP_ING!"
echo Service and ingress applied

echo.
echo === Waiting for deployment rollout ===
kubectl rollout status deployment\!IMAGE_NAME! -n "!NAMESPACE!"
if !ERRORLEVEL! neq 0 (
    echo Deployment rollout failed
    echo Rollback instructions:
    echo   kubectl rollout undo deployment/!IMAGE_NAME! -n !NAMESPACE!
    exit /b 1
)
echo Deployment rollout completed successfully

echo.
echo === Pods ===
kubectl get pods -n "!NAMESPACE!"
echo.
echo === Services ===
kubectl get svc -n "!NAMESPACE!"
echo.
echo === Ingress ===
kubectl get ingress -n "!NAMESPACE!"

echo.
echo === Application URL ===
echo https://!NAMESPACE!.example.com

echo.
echo === Deployment complete ===
echo To rollback: kubectl rollout undo deployment/!IMAGE_NAME! -n !NAMESPACE!

endlocal
