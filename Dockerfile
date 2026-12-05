# Stage 1: Build
FROM mcr.microsoft.com/dotnet/framework/sdk:4.7.2-windowsservercore-ltsc2019 AS build
SHELL ["powershell", "-Command"]
WORKDIR /src

# Copy packages.config and restore NuGet packages first for better caching
COPY DotNetFrameworkProject_CE040_CE087/Tour_Management/packages.config DotNetFrameworkProject_CE040_CE087/Tour_Management/
RUN nuget restore DotNetFrameworkProject_CE040_CE087/Tour_Management/packages.config -SolutionDir DotNetFrameworkProject_CE040_CE087

# Copy the solution and project files
COPY . .

# Build and publish the project
WORKDIR /src/DotNetFrameworkProject_CE040_CE087/Tour_Management
RUN msbuild Tour_Management.csproj /p:Configuration=Release /p:DeployOnBuild=true /p:publishUrl=C:\publish /p:DebugSymbols=false

# Stage 2: Runtime
FROM mcr.microsoft.com/dotnet/framework/aspnet:4.7.2-windowsservercore-ltsc2019 AS runtime
SHELL ["powershell", "-Command"]
WORKDIR /inetpub/wwwroot

# Set environment variables for production
ENV ASPNET_ENV=Production

# Copy published output from build stage
COPY --from=build C:\publish .

# Remove unnecessary files to reduce image size
RUN powershell -Command "Get-ChildItem -Recurse -Include *.pdb,*.cs,*.csproj,*.sln,*.config,*.user,*.suo | Where-Object { $_.Name -ne 'Web.config' } | Remove-Item -Force"

# Expose port 80 (IIS default)
EXPOSE 80
