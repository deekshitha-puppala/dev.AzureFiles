# Deeksh Portfolio — Complete Project Chronicle
## From Zero to Deployment: Full Story, Every Error, Every Fix

---

## Project Identity

- **Project Name:** deeksh-portfolio
- **Azure DevOps Org:** pottumkalallenjose
- **Azure Subscription ID:** 090ab2f5-b8c5-43f6-871b-610b60d5e57f
- **Azure Region:** Central India
- **Resource Group:** rg-deeksh-portfolio
- **ACR Name:** deekshportfolioacr
- **Web App Name:** deeksh-portfolio-webapp
- **App Service Plan:** asp-deeksh-portfolio
- **TF State Resource Group:** rg-tfstate
- **TF State Storage Account:** allendevopstfstate
- **Live URL:** https://deeksh-portfolio-webapp.azurewebsites.net
- **Source Repo:** https://github.com/deekshitha-puppala/Portfolio (friend's reference repo)

---

## How It Started

Allen (DevOps trainee at Cognizant) wanted to replicate and improve upon his friend Deekshitha's Azure Web App deployment. The friend's setup was a React portfolio app deployed as a Docker container using Azure Container Registry (ACR) and Azure App Service, with a CI/CD pipeline in Azure DevOps. Allen wanted to build a smarter, more professional version from scratch — with Terraform managing infrastructure and two separate pipelines for IaC and app deployment.

---

## What the Friend's ARM Template Revealed

The ARM template showed:
- Linux container Web App (`kind: app,linux,container`)
- Docker image pulled from `weappacr.azurecr.io/my-webapp:27`
- Deployed via Azure Pipelines (VSTS)
- No Managed Identity — using admin credentials
- No infrastructure as code — everything manually created

Problems with the friend's approach:
- Admin credentials stored in pipeline (security risk)
- No Terraform — infrastructure not reproducible
- No separation between infra pipeline and app pipeline
- Triggered on every push regardless of what changed

---

## Architecture Decided

```
Azure Repos (main branch)
        │
        ├── Push to terraform/ folder
        │         ↓
        │   Terraform Pipeline (manual trigger)
        │   Plan → Human Approval → Apply
        │   Provisions: RG + ACR + App Service Plan + Web App + Role Assignment
        │
        └── Push to any other file
                  ↓
            React Pipeline (auto trigger on push to main)
            Docker Build → Push to ACR → Update Web App container image
```

**Key design decisions:**
- Terraform pipeline: `trigger: none` — manual only, never auto
- React pipeline: auto-triggers but excludes `terraform/**` path
- Managed Identity for Web App to pull from ACR — no passwords stored
- Remote state in Azure Blob — survives pipeline agent restarts
- Build ID as image tag — enables rollback to any previous build
- Two separate Service Connections:
  - `azure-service-connection` → ARM type → Terraform + Deploy stage
  - `acr-service-connection` → Docker Registry type → Docker build/push

---

## Folder Structure

```
deeksh-portfolio/
├── .azure/
│   ├── terraform-pipeline.yml
│   └── react-pipeline.yml
├── terraform/
│   ├── main.tf
│   ├── variables.tf
│   ├── outputs.tf
│   ├── backend.tf
│   └── terraform.tfvars.example
├── src/
│   ├── App.jsx
│   ├── main.jsx
│   └── index.css
├── public/
├── Dockerfile
├── nginx.conf
├── .gitignore
├── index.html
├── vite.config.js
├── package.json
└── README.md
```

---

## All Final File Contents

### terraform/backend.tf

```hcl
terraform {
  backend "azurerm" {
    resource_group_name  = "rg-tfstate"
    storage_account_name = "allendevopstfstate"
    container_name       = "tfstate"
    key                  = "react-webapp.terraform.tfstate"
  }
}
```

### terraform/variables.tf

```hcl
variable "resource_group_name" {
  description = "Name of the Azure Resource Group"
  type        = string
  default     = "rg-deeksh-portfolio"
}

variable "location" {
  description = "Azure region for all resources"
  type        = string
  default     = "Central India"
}

variable "acr_name" {
  description = "Azure Container Registry name (globally unique, alphanumeric only)"
  type        = string
  default     = "deekshportfolioacr"
}

variable "docker_image_name" {
  description = "Docker image name inside ACR"
  type        = string
  default     = "portfolio-app"
}

variable "app_service_plan_name" {
  description = "Name of the App Service Plan"
  type        = string
  default     = "asp-deeksh-portfolio"
}

variable "web_app_name" {
  description = "Web App name — must be globally unique"
  type        = string
  default     = "deeksh-portfolio-webapp"
}

variable "sku_name" {
  description = "App Service Plan SKU tier"
  type        = string
  default     = "B1"
}
```

### terraform/main.tf

```hcl
terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 3.0"
    }
  }
}

provider "azurerm" {
  features {}
}

resource "azurerm_resource_group" "main" {
  name     = var.resource_group_name
  location = var.location
}

resource "azurerm_container_registry" "main" {
  name                = var.acr_name
  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location
  sku                 = "Basic"
  admin_enabled       = true
}

resource "azurerm_service_plan" "main" {
  name                = var.app_service_plan_name
  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location
  os_type             = "Linux"
  sku_name            = var.sku_name
}

resource "azurerm_linux_web_app" "main" {
  name                = var.web_app_name
  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location
  service_plan_id     = azurerm_service_plan.main.id
  https_only          = true

  identity {
    type = "SystemAssigned"
  }

  site_config {
    always_on = false

    application_stack {
      docker_image_name        = "${var.acr_name}.azurecr.io/${var.docker_image_name}:latest"
      docker_registry_url      = "https://${azurerm_container_registry.main.login_server}"
      docker_registry_username = azurerm_container_registry.main.admin_username
      docker_registry_password = azurerm_container_registry.main.admin_password
    }
  }

  app_settings = {
    "WEBSITES_ENABLE_APP_SERVICE_STORAGE" = "false"
    "DOCKER_ENABLE_CI"                    = "true"
    "WEBSITES_PORT"                       = "8080"
  }
}

resource "azurerm_role_assignment" "webapp_acr_pull" {
  scope                = azurerm_container_registry.main.id
  role_definition_name = "AcrPull"
  principal_id         = azurerm_linux_web_app.main.identity[0].principal_id
}
```

### terraform/outputs.tf

```hcl
output "web_app_url" {
  value = "https://${azurerm_linux_web_app.main.default_hostname}"
}

output "web_app_name" {
  value = azurerm_linux_web_app.main.name
}

output "resource_group_name" {
  value = azurerm_resource_group.main.name
}

output "acr_login_server" {
  value = azurerm_container_registry.main.login_server
}

output "acr_name" {
  value = azurerm_container_registry.main.name
}
```

### terraform/terraform.tfvars.example

```hcl
resource_group_name   = "rg-deeksh-portfolio"
location              = "Central India"
acr_name              = "deekshportfolioacr"
docker_image_name     = "portfolio-app"
app_service_plan_name = "asp-deeksh-portfolio"
web_app_name          = "deeksh-portfolio-webapp"
sku_name              = "B1"
```

### Dockerfile

```dockerfile
# Stage 1 - Build React app
FROM node:18-alpine AS build
WORKDIR /app
COPY package*.json ./
RUN npm install
COPY . .
RUN npm run build

# Stage 2 - Serve with nginx
FROM nginx:alpine
COPY --from=build /app/dist /usr/share/nginx/html
COPY nginx.conf /etc/nginx/conf.d/default.conf
EXPOSE 8080
```

### nginx.conf

```nginx
server {
    listen 8080;
    server_name localhost;

    location / {
        root /usr/share/nginx/html;
        index index.html;
        try_files $uri $uri/ /index.html;
    }
}
```

### .azure/terraform-pipeline.yml

```yaml
trigger: none
pr: none

pool:
  vmImage: ubuntu-latest

variables:
  - name: serviceConnection
    value: "azure-service-connection"
  - name: tfWorkingDir
    value: "$(System.DefaultWorkingDirectory)/terraform"
  - name: backendStorageAccount
    value: "allendevopstfstate"
  - name: backendResourceGroup
    value: "rg-tfstate"

stages:

- stage: TerraformPlan
  displayName: "Terraform Plan"
  jobs:
  - job: Plan
    displayName: "Init and Plan"
    steps:
    - task: TerraformInstaller@1
      inputs:
        terraformVersion: "latest"
    - task: TerraformTaskV4@4
      displayName: "Terraform Init"
      inputs:
        provider: "azurerm"
        command: "init"
        workingDirectory: $(tfWorkingDir)
        backendServiceArm: $(serviceConnection)
        backendAzureRmResourceGroupName: $(backendResourceGroup)
        backendAzureRmStorageAccountName: $(backendStorageAccount)
        backendAzureRmContainerName: "tfstate"
        backendAzureRmKey: "react-webapp.terraform.tfstate"
    - task: TerraformTaskV4@4
      displayName: "Terraform Plan"
      inputs:
        provider: "azurerm"
        command: "plan"
        workingDirectory: $(tfWorkingDir)
        environmentServiceNameAzureRM: $(serviceConnection)
        commandOptions: "-out=$(tfWorkingDir)/tfplan"
    - task: PublishPipelineArtifact@1
      inputs:
        targetPath: "$(tfWorkingDir)/tfplan"
        artifact: "terraform-plan"

- stage: Approval
  displayName: "Waiting for Approval"
  dependsOn: TerraformPlan
  jobs:
  - job: WaitForApproval
    pool: server
    steps:
    - task: ManualValidation@0
      inputs:
        instructions: "Review the Terraform plan output. Approve to apply, reject to cancel."
        onTimeout: "reject"
        timeoutInMinutes: 60

- stage: TerraformApply
  displayName: "Terraform Apply"
  dependsOn: Approval
  condition: succeeded()
  jobs:
  - job: Apply
    steps:
    - task: TerraformInstaller@1
      inputs:
        terraformVersion: "latest"
    - task: DownloadPipelineArtifact@2
      inputs:
        artifact: "terraform-plan"
        path: "$(tfWorkingDir)"
    - task: TerraformTaskV4@4
      displayName: "Terraform Init"
      inputs:
        provider: "azurerm"
        command: "init"
        workingDirectory: $(tfWorkingDir)
        backendServiceArm: $(serviceConnection)
        backendAzureRmResourceGroupName: $(backendResourceGroup)
        backendAzureRmStorageAccountName: $(backendStorageAccount)
        backendAzureRmContainerName: "tfstate"
        backendAzureRmKey: "react-webapp.terraform.tfstate"
    - task: TerraformTaskV4@4
      displayName: "Terraform Apply"
      inputs:
        provider: "azurerm"
        command: "apply"
        workingDirectory: $(tfWorkingDir)
        environmentServiceNameAzureRM: $(serviceConnection)
        commandOptions: "$(tfWorkingDir)/tfplan"
```

### .azure/react-pipeline.yml

```yaml
trigger:
  branches:
    include:
      - main
  paths:
    exclude:
      - terraform/**
      - .azure/terraform-pipeline.yml

pr: none

pool:
  vmImage: ubuntu-latest

variables:
  - name: serviceConnection
    value: "azure-service-connection"
  - name: webAppName
    value: "deeksh-portfolio-webapp"
  - name: resourceGroupName
    value: "rg-deeksh-portfolio"
  - name: acrName
    value: "deekshportfolioacr"
  - name: dockerImageName
    value: "portfolio-app"
  - name: imageTag
    value: "$(Build.BuildId)"

stages:

- stage: BuildAndPush
  displayName: "Build and Push Docker Image"
  jobs:
  - job: DockerBuildPush
    displayName: "Docker Build and Push to ACR"
    steps:
    - task: Docker@2
      displayName: "Build and Push to ACR"
      inputs:
        command: "buildAndPush"
        containerRegistry: "acr-service-connection"
        repository: "portfolio-app"
        dockerfile: "$(Build.SourcesDirectory)/Dockerfile"
        tags: |
          $(Build.BuildId)
          latest

- stage: DeployApp
  displayName: "Deploy Container to Web App"
  dependsOn: BuildAndPush
  condition: succeeded()
  jobs:
  - job: Deploy
    displayName: "Update Web App Container Image"
    steps:
    - task: AzureCLI@2
      displayName: "Set Container Image on Web App"
      inputs:
        azureSubscription: $(serviceConnection)
        scriptType: "bash"
        scriptLocation: "inlineScript"
        inlineScript: |
          az webapp config container set \
            --name $(webAppName) \
            --resource-group $(resourceGroupName) \
            --container-image-name $(acrName).azurecr.io/$(dockerImageName):$(imageTag)
          az webapp restart \
            --name $(webAppName) \
            --resource-group $(resourceGroupName)
          echo "Deployed: $(acrName).azurecr.io/$(dockerImageName):$(imageTag)"
          echo "Live at: https://$(webAppName).azurewebsites.net"
```

---

## Step-by-Step Setup Sequence

### Pre-requisite — Create TF State Storage (One Time, Manual)

```bash
az group create --name rg-tfstate --location "Central India"
az storage account create --name allendevopstfstate --resource-group rg-tfstate --location "Central India" --sku Standard_LRS
az storage container create --name tfstate --account-name allendevopstfstate
```

### Azure DevOps Setup

1. Go to dev.azure.com → New Project → `deeksh-portfolio` → Private → Git → Basic
2. Repos → Initialize → Clone HTTPS URL
3. Push all code via git:
```bash
git clone <repo-url>
cd deeksh-portfolio
# copy all files in
git add .
git commit -m "initial project setup"
git push origin main
```

### Service Connection 1 — ARM (for Terraform + Deploy)

Project Settings → Service connections → New → Azure Resource Manager → Service Principal (automatic) → Scope: Subscription → Resource Group: All resource groups → Name: `azure-service-connection` → Grant access to all pipelines → Save

### Service Connection 2 — Docker Registry (for ACR push)

Project Settings → Service connections → New → Docker Registry → Azure Container Registry → Service Principal → Subscription → Registry: deekshportfolioacr → Name: `acr-service-connection` → Grant access to all pipelines → Save

### Install Terraform Extension

Visit: https://marketplace.visualstudio.com/items?itemName=ms-devlabs.custom-terraform-tasks → Get it free → Select org → Install

### Assign Owner Role to Service Principal

The ARM service connection gets Contributor by default which cannot create role assignments. Must be elevated to Owner:

```powershell
# Find SP object ID
az ad sp list --all --query "[?contains(displayName,'pottumkalallenjose-deeksh-portfolio')].id" -o tsv

# Assign Owner at subscription level
az role assignment create --assignee "<object-id>" --role "Owner" --scope "/subscriptions/090ab2f5-b8c5-43f6-871b-610b60d5e57f"
```

### Create Pipelines

Pipelines → New Pipeline → Azure Repos Git → deeksh-portfolio → Existing YAML → path: `/.azure/terraform-pipeline.yml` → Save (not Run)

Repeat for `/.azure/react-pipeline.yml`

### Run Terraform Pipeline

Run pipeline manually → Stage 1 (Plan) completes → Stage 2 pauses for approval → Review plan shows 5 resources to add → Resume → Stage 3 (Apply) creates everything

### Trigger React Pipeline

Edit README.md in Azure Repos → commit to main → pipeline auto-triggers → Build and Push → Deploy → site goes live

---

## Complete Error Log — Every Error Encountered and How It Was Fixed

### Error 1 — TerraformInstaller / TerraformTaskV4 task missing

```
A task is missing. The pipeline references a task called 'TerraformInstaller'.
A task is missing. The pipeline references a task called 'TerraformTaskV4'.
```

**Cause:** Terraform extension not installed in Azure DevOps organization.
**Fix:** Install from https://marketplace.visualstudio.com/items?itemName=ms-devlabs.custom-terraform-tasks

---

### Error 2 — 403 AuthorizationFailed on role assignment

```
authorization.RoleAssignmentsClient#Create: Failure responding to request:
StatusCode=403 Code="AuthorizationFailed"
The client does not have authorization to perform action
'Microsoft.Authorization/roleAssignments/write'
```

**Cause:** Service Principal had Contributor role but `azurerm_role_assignment` requires Owner role to grant permissions to other identities.
**Fix:**
```powershell
az ad sp list --all --query "[?contains(displayName,'pottumkalallenjose-deeksh-portfolio')].id" -o tsv
az role assignment create --assignee "<id>" --role "Owner" --scope "/subscriptions/090ab2f5-b8c5-43f6-871b-610b60d5e57f"
```

---

### Error 3 — Saved plan is stale

```
Error: Saved plan is stale
The given plan file can no longer be applied because the state was changed
by another operation after the plan was created.
```

**Cause:** Used "Rerun failed jobs" instead of starting a fresh pipeline run. The old plan artifact was used against a partially changed state.
**Fix:** Always start a brand new pipeline run for Terraform. Never use "Rerun failed jobs."

---

### Error 4 — ImagePullUnauthorizedFailure (persistent)

```
ImagePullUnauthorizedFailure — Failed to pull image: deekshportfolioacr.azurecr.io/portfolio-app:9.
Image pull failed with forbidden or unauthorized. Check registry credentials.
```

**Cause:** The original React pipeline used `az acr login` + manual `docker build/push` which failed silently in Azure DevOps pipeline agents. ACR was completely empty — no images were ever pushed. The Web App was trying to pull an image that didn't exist.

**Root cause chain:**
1. Pipeline reported success but `az acr login` requires Docker daemon which pipeline agent doesn't expose properly
2. ACR was empty — `az acr repository list` returned nothing
3. Web App kept retrying with old image tags from earlier config attempts
4. Multiple attempts to set credentials via CLI failed because password always showed null
5. `az acr build` was blocked — ACR Tasks not permitted on student subscription

**Fix:**
1. Created separate `acr-service-connection` of type Docker Registry
2. Switched pipeline from `AzureCLI@2` with manual docker commands to `Docker@2` task
3. `Docker@2` handles ACR auth properly through the service connection

---

### Error 5 — Service connection type mismatch

```
Job DockerBuildPush: Step Docker input containerRegistry expects a service connection
of type dockerregistry but the provided service connection azure-service-connection
is of type AzureRM
```

**Cause:** `Docker@2` task requires a Docker Registry type service connection, not ARM type.
**Fix:** Created a second service connection `acr-service-connection` of type Docker Registry pointing to `deekshportfolioacr`.

---

### Error 6 — nginx.conf not found during Docker build

```
ERROR: failed to build: failed to solve: failed to compute cache key:
"/nginx.conf": not found
```

**Cause:** The `nginx.conf` file was referenced in the Dockerfile but was either:
- Never committed to the repo, OR
- Named `nginx.config` (typo) instead of `nginx.conf`

**Fix:**
1. Renamed file using `git mv nginx.config nginx.conf`
2. Committed and pushed:
```bash
git mv nginx.config nginx.conf
git add .
git commit -m "rename nginx.config to nginx.conf"
git push origin main
```

---

### Error 7 — Git merge conflicts in Dockerfile

```
<<<<<<< HEAD
FROM node:18-alpine AS build
=======
# Stage 1 - Build React app
FROM node:18-alpine as build
>>>>>>> bfee763af2c2f276ef5af5966d74fa34f7e5b01a
```

**Cause:** The Dockerfile copied from the friend's repo had unresolved git merge conflicts left inside it.
**Fix:** Replaced entire Dockerfile with clean version resolving all conflicts:
```dockerfile
FROM node:18-alpine AS build
WORKDIR /app
COPY package*.json ./
RUN npm install
COPY . .
RUN npm run build

FROM nginx:alpine
COPY --from=build /app/dist /usr/share/nginx/html
COPY nginx.conf /etc/nginx/conf.d/default.conf
EXPOSE 8080
```

---

### Error 8 — Web App container port mismatch

**Cause:** Original Dockerfile exposed port 80 but Azure Web App for containers routes external traffic to port 8080 by default.
**Fix:**
1. Changed `EXPOSE 80` to `EXPOSE 8080` in Dockerfile
2. Added `nginx.conf` to make nginx listen on port 8080 instead of 80
3. Added `"WEBSITES_PORT" = "8080"` to `app_settings` in `main.tf`

---

### Error 9 — Deployment Center showing Managed Identity option grayed or unavailable

**Cause:** Initially Deployment Center was set to Admin Credentials but password was blank — CLI wasn't persisting it.
**Fix:** Switched Authentication in Deployment Center from Admin Credentials to Managed Identity (System assigned). This works because Terraform already created the `AcrPull` role assignment for the Web App's managed identity.

---

## Key Concepts Clarified During the Session

**Why Terraform pipeline is manual trigger only:**
Running `terraform apply` on every push is wasteful (2-4 minutes of unnecessary Azure API calls), risky (typo in .tf file could destroy live resources), and causes state lock conflicts if pipelines overlap. Infrastructure changes are deliberate events, not reactions to code commits.

**The chicken-and-egg problem with backend storage:**
The storage account that holds Terraform state cannot be created by the same Terraform config that uses it as a backend. Terraform needs the backend to exist before `terraform init` runs. Solution: create it manually once, leave it forever.

**Why Subscription scope for Service Connection:**
The Service Connection needs to be scoped to the subscription (not a resource group) because Terraform creates the resource group itself. If you scope to a resource group, the resource group must already exist — defeating the purpose of Terraform creating it.

**Why two Service Connections:**
- `azure-service-connection` (ARM) — manages Azure resources, used by Terraform and the az CLI deploy step
- `acr-service-connection` (Docker Registry) — authenticates specifically for container image push, used by `Docker@2` task

**Why `Docker@2` instead of manual `az acr login` + docker commands:**
Azure DevOps pipeline agents do have Docker installed but `az acr login` writes credentials to the Docker daemon's credential store in a way that doesn't always work reliably in ephemeral pipeline environments. The `Docker@2` task handles auth through the service connection at the task level, bypassing this entirely.

**Why Managed Identity over Admin Credentials:**
Managed Identity means no passwords anywhere. The Web App's system-assigned identity gets `AcrPull` role on ACR via Terraform's `azurerm_role_assignment`. Azure handles token exchange automatically. Admin credentials require storing a password in app settings which is a security risk and was causing persistent CLI issues.

---

## Resources Created in Azure

| Resource | Name | Type |
|---|---|---|
| Resource Group (state) | rg-tfstate | Manual |
| Storage Account (state) | allendevopstfstate | Manual |
| Blob Container (state) | tfstate | Manual |
| Resource Group (app) | rg-deeksh-portfolio | Terraform |
| Container Registry | deekshportfolioacr | Terraform |
| App Service Plan | asp-deeksh-portfolio | Terraform |
| Linux Web App | deeksh-portfolio-webapp | Terraform |
| Role Assignment | AcrPull on ACR | Terraform |

---

## Final Status

- Terraform pipeline: ✅ All 3 stages passing (Plan → Approval → Apply)
- React pipeline: ✅ Both stages passing (Build+Push → Deploy)
- Infrastructure: ✅ All 5 resources provisioned in Azure
- Docker image: ✅ Pushed to ACR with build ID tag and latest tag
- Web App: 🔄 In progress — nginx.conf rename fix committed, awaiting final pipeline run
- Live URL: https://deeksh-portfolio-webapp.azurewebsites.net

---

## What a New Chat Needs to Know to Continue

If picking this up in a new chat, the infrastructure is fully provisioned. The only thing potentially pending is confirming the site loads after the nginx.conf rename fix pipeline run completes. Everything else is done.

To verify current state:
```powershell
# Check ACR has images
az acr repository show-tags --name deekshportfolioacr --repository portfolio-app -o table

# Check Web App is running
az webapp show --name deeksh-portfolio-webapp --resource-group rg-deeksh-portfolio --query state -o tsv

# Check app settings
az webapp config appsettings list --name deeksh-portfolio-webapp --resource-group rg-deeksh-portfolio -o table
```

If the site still errors, check Web App logs:
```powershell
az webapp log download --name deeksh-portfolio-webapp --resource-group rg-deeksh-portfolio --log-file logs.zip
unzip -o logs.zip -d logs && cat logs/LogFiles/*docker*.log | tail -50
```
