# Deeksh Portfolio

A React-based portfolio web application deployed on Azure Web App using Docker containers, Azure Container Registry (ACR), Terraform for infrastructure provisioning,and Azure Pipelines for CI/CD automation.

---

## Live URL

```
https://deeksh-portfolio-webapp.azurewebsites.net
```

---

## Architecture Overview

```
Developer pushes code to Azure Repos (main branch)
          │
          ▼
React Pipeline triggers automatically
          │
          ├── Docker build (React app → nginx container)
          ├── Push image to Azure Container Registry
          └── Update Azure Web App with new container image
                    │
                    ▼
          Live at https://deeksh-portfolio-webapp.azurewebsites.net


Terraform Pipeline (manual trigger only)
          │
          ├── terraform plan  → shows what will change
          ├── Manual Approval → human reviews and approves
          └── terraform apply → creates/updates infrastructure
```

### Infrastructure (managed by Terraform)

| Resource | Name |
|---|---|
| Resource Group | rg-deeksh-portfolio |
| Azure Container Registry | deekshportfolioacr |
| App Service Plan | asp-deeksh-portfolio |
| Linux Web App | deeksh-portfolio-webapp |
| Role Assignment | AcrPull (Web App → ACR) |

---

## Project Structure

```
deeksh-portfolio/
├── .azure/
│   ├── terraform-pipeline.yml    ← IaC pipeline (manual trigger)
│   └── react-pipeline.yml        ← App CI/CD pipeline (auto on push)
├── terraform/
│   ├── main.tf                   ← All Azure resource definitions
│   ├── variables.tf              ← Input variable declarations
│   ├── outputs.tf                ← Output values after apply
│   ├── backend.tf                ← Remote state configuration
│   └── terraform.tfvars.example  ← Template for local values
├── src/
│   ├── App.jsx
│   ├── main.jsx
│   └── index.css
├── public/
├── Dockerfile                    ← Multi-stage build (Node → nginx)
├── nginx.conf                    ← nginx config (port 8080 + SPA routing)
├── .gitignore
├── index.html
├── vite.config.js
├── package.json
└── README.md
```

---

## Tech Stack

| Layer | Technology |
|---|---|
| Frontend | React + Vite |
| Container | Docker (multi-stage build) |
| Web Server | nginx (alpine) |
| Container Registry | Azure Container Registry |
| Hosting | Azure App Service (Linux container) |
| Infrastructure as Code | Terraform (azurerm ~> 3.0) |
| CI/CD | Azure Pipelines |
| State Backend | Azure Blob Storage |

---

## Prerequisites

Before running anything, these must exist:

**1. Azure Subscription** with Owner role access

**2. Terraform state storage account** — create once manually:

```bash
az group create --name rg-tfstate --location "Central India"

az storage account create \
  --name allendevopstfstate \
  --resource-group rg-tfstate \
  --location "Central India" \
  --sku Standard_LRS

az storage container create \
  --name tfstate \
  --account-name allendevopstfstate
```

**3. Azure DevOps project** with:
- Azure Repos containing this codebase
- Two Service Connections:
  - `azure-service-connection` — Azure Resource Manager, Subscription scope, All resource groups
  - `acr-service-connection` — Docker Registry, Azure Container Registry, pointing to `deekshportfolioacr`
- Terraform extension installed from the marketplace:
  https://marketplace.visualstudio.com/items?itemName=ms-devlabs.custom-terraform-tasks

**4. Owner role on subscription** assigned to the Service Principal:

```bash
# Get the service principal object ID
az ad sp list --all --query "[?contains(displayName,'<your-devops-project-name>')].id" -o tsv

# Assign Owner role
az role assignment create \
  --assignee "<object-id>" \
  --role "Owner" \
  --scope "/subscriptions/<your-subscription-id>"
```

> Owner role is required because Terraform creates a role assignment (`AcrPull`) for the Web App's managed identity. Contributor role cannot create role assignments.

---

## Setup and Deployment

### Step 1 — Push code to Azure Repos

```bash
git clone <your-azure-repos-url>
cd deeksh-portfolio
# copy all project files in
git add .
git commit -m "initial project setup"
git push origin main
```

### Step 2 — Configure terraform.tfvars locally (optional)

```bash
cp terraform/terraform.tfvars.example terraform/terraform.tfvars
# edit terraform.tfvars with your values
```

> `terraform.tfvars` is gitignored and never committed.

### Step 3 — Run the Terraform Pipeline (first time only)

1. Go to Azure DevOps → Pipelines → Terraform pipeline
2. Click **Run pipeline** manually
3. Wait for Stage 1 (Plan) to complete — review what will be created
4. Click **Resume** at the approval gate
5. Wait for Stage 3 (Apply) to finish
6. Verify resources in portal.azure.com → Resource Groups → `rg-deeksh-portfolio`

### Step 4 — Deploy the App

Any push to `main` branch automatically triggers the React pipeline:

```bash
git add .
git commit -m "your change"
git push origin main
```

The pipeline will:
1. Build a Docker image from the Dockerfile
2. Tag it with the build ID and `latest`
3. Push both tags to ACR
4. Update the Web App to use the new image tag
5. Restart the Web App

---

## Pipeline Details

### Terraform Pipeline (`terraform-pipeline.yml`)

| Trigger | Manual only (`trigger: none`) |
|---|---|
| Stage 1 | Terraform Init + Plan |
| Stage 2 | Manual approval gate (60 min timeout) |
| Stage 3 | Terraform Apply using saved plan artifact |
| Service Connection | `azure-service-connection` (ARM) |

> Never use "Rerun failed jobs" for Terraform — always start a fresh run so a new plan is generated against current state.

### React Pipeline (`react-pipeline.yml`)

| Trigger | Push to `main` (excludes `terraform/**`) |
|---|---|
| Stage 1 | Docker build + push to ACR (build ID tag + latest tag) |
| Stage 2 | `az webapp config container set` + `az webapp restart` |
| Service Connections | `acr-service-connection` (Docker) + `azure-service-connection` (ARM) |

---

## Docker Build

The Dockerfile uses a multi-stage build:

**Stage 1 — Build**
- Base: `node:18-alpine`
- Runs `npm install` and `npm run build`
- Output: `/app/dist` (Vite build output)

**Stage 2 — Serve**
- Base: `nginx:alpine`
- Copies `/app/dist` into nginx html directory
- Copies `nginx.conf` to configure port 8080 and SPA routing
- Exposes port 8080

### Why nginx.conf is needed

Azure Web App for containers routes traffic to port **8080** by default. nginx by default listens on port **80**. The `nginx.conf` file makes nginx listen on 8080 and also configures `try_files $uri $uri/ /index.html` which is required for React single-page application routing — without it, refreshing any route other than `/` would return a 404.

---

## Environment Variables

| Variable | Value | Purpose |
|---|---|---|
| `WEBSITES_PORT` | `8080` | Tells Azure which port the container listens on |
| `WEBSITES_ENABLE_APP_SERVICE_STORAGE` | `false` | Disables persistent storage mount (not needed for static app) |
| `DOCKER_ENABLE_CI` | `true` | Enables continuous deployment webhook from ACR |

---

## Security Design

- **No passwords stored anywhere** — Web App uses System Assigned Managed Identity to pull from ACR
- **AcrPull role** assigned to Web App identity via Terraform role assignment — minimum required permissions
- **HTTPS only** enforced on the Web App
- **Service Principal credentials** stored in Azure DevOps Service Connections — never in code or pipeline YAML
- **terraform.tfvars** gitignored — real values never committed
- **Terraform state** stored in Azure Blob with Standard LRS — not in the repo

---

## Useful Commands

```bash
# Check what images are in ACR
az acr repository show-tags --name deekshportfolioacr --repository portfolio-app -o table

# Check Web App running state
az webapp show --name deeksh-portfolio-webapp --resource-group rg-deeksh-portfolio --query state -o tsv

# Check Web App app settings
az webapp config appsettings list --name deeksh-portfolio-webapp --resource-group rg-deeksh-portfolio -o table

# Download Web App logs
az webapp log download --name deeksh-portfolio-webapp --resource-group rg-deeksh-portfolio --log-file logs.zip

# Restart Web App manually
az webapp restart --name deeksh-portfolio-webapp --resource-group rg-deeksh-portfolio

# Rollback to a specific image tag
az webapp config container set \
  --name deeksh-portfolio-webapp \
  --resource-group rg-deeksh-portfolio \
  --container-image-name deekshportfolioacr.azurecr.io/portfolio-app:<build-id>
```

---

## Common Issues

| Error | Cause | Fix |
|---|---|---|
| `TerraformInstaller task missing` | Terraform extension not installed | Install from marketplace link above |
| `403 AuthorizationFailed on role assignment` | Service Principal only has Contributor | Assign Owner role at subscription level |
| `Saved plan is stale` | Used "Rerun failed jobs" on Terraform | Always start a full new pipeline run |
| `ImagePullUnauthorizedFailure` | ACR credentials not set or wrong auth method | Use Managed Identity in Deployment Center |
| `manifest not found` | ACR is empty — pipeline never pushed | Check pipeline logs, switch to Docker@2 task |
| `containerRegistry expects dockerregistry type` | Wrong service connection type for Docker@2 | Create a separate Docker Registry service connection |
| `nginx.conf not found` | File not committed or wrong filename | Ensure `nginx.conf` (not `.config`) is in repo root |

---

## Teardown

To destroy all provisioned resources when no longer needed:

```bash
# Run from terraform/ directory
terraform destroy
```

Or run the Terraform pipeline with `destroy` command. The `rg-tfstate` resource group and state storage account should be kept if you plan to rebuild.

> ⚠️ The AKS cluster costs approximately $2.50/day — tear down when not actively needed. This project uses Web App only (no AKS) so ongoing cost is minimal (B1 tier ~$13/month).