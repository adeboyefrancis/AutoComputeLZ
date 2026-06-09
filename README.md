# Build a Secure, Standardised Compute Landing Zone Using Azure CLI + Governance Controls

## Overview

This project demonstrates how to design and deploy a secure, standardised Azure Compute Landing Zone using Azure CLI and automation-first principles.

The solution provides:

- Standardised networking
- Secure Linux VM provisioning
- Azure Managed Identity
- Azure Key Vault integration
- Azure Arc governance and inventory
- Azure Monitor + VM Insights
- Log Analytics Workspace
- Cost governance and budget controls
- SSH key-based authentication
- Automation using Makefile
- End-to-end validation and observability

---

## Architecture

The following diagram shows the Azure Compute Landing Zone Architecture

![Azure Compute Landing Zone Architecture](diagrams/securevm.svg)

> Editable Source available at `diagrams/securevm.excalidraw`

---

## Azure Documentation Reference

- [Microsoft Documentation](<(https://learn.microsoft.com/en-us/azure/?product=popular)>)
- [az group](https://learn.microsoft.com/en-us/cli/azure/group)
- [az network vnet](https://learn.microsoft.com/en-us/cli/azure/network)
- [az network nsg](https://learn.microsoft.com/en-us/cli/azure/network/nsg)
- [az vm](https://learn.microsoft.com/en-us/cli/azure/vm)
- [az monitor](https://learn.microsoft.com/en-us/cli/azure/monitor)
- [az policy](https://learn.microsoft.com/en-us/cli/azure/policy)
- [az tag](https://learn.microsoft.com/en-us/cli/azure/tag)

---

## Prerequisites

- Azure Subscription
- Contributor access to target subscription
- Azure CLI installed
- SSH client installed
- Make installed (optional but recommended)

Verify Azure CLI:

```bash
az version
```

Authenticate:

```bash
az login
```

Confirm subscription:

```bash
az account show
```

---

## Set Environment Variables

Create a `.env` file:

```bash
LOCATION=eastus
RESOURCE_GROUP=rg-dev-linux-vm
VNET_NAME=vnet-dev
VNET_ADDRESS_PREFIX=10.10.0.0/16
SUBNET_NAME=compute-subnet
SUBNET_PREFIX=10.10.1.0/24
NSG_NAME=nsg-compute
VM_NAME=vm-linux-dev01
VM_SIZE=Standard_B2s
IMAGE=Ubuntu2204
ADMIN_USERNAME=azureuser
LOG_ANALYTICS_NAME=law-dev-linux
KEYVAULT_NAME=kv-dev-linux
MONTHLY_BUDGET=50
TAGS="Environment=Development Project=CRLabs CostCenter=CloudOps"
```

---

## SSH Key Management

Generate an SSH key pair locally:

```bash
mkdir -p ssh

ssh-keygen \
-t ed25519 \
-f ssh/dev_vm \
-C "landingzone-dev"
```

Generated:

```text
ssh/
├── dev_vm
└── dev_vm.pub
```

Secure permissions:

```bash
chmod 600 ssh/dev_vm
```

## Recommended Practices

- Keep private key on local workstation only
- Store backup in encrypted password manager
- Never commit private keys to Git
- Never upload private keys to Azure Key Vault

---

## 1. Create Resource Group

```bash
az group create \
--name $RESOURCE_GROUP \
--location $LOCATION \
--tags $TAGS
```

Verify:

```bash
az group show \
--name $RESOURCE_GROUP \
-o table
```

---

## 2. Build Secure Networking

### Create Virtual Network

```bash
az network vnet create \
--resource-group $RESOURCE_GROUP \
--name $VNET_NAME \
--address-prefix $VNET_ADDRESS_PREFIX \
--location $LOCATION
```

### Create Subnet

```bash
az network vnet subnet create \
--resource-group $RESOURCE_GROUP \
--vnet-name $VNET_NAME \
--name $SUBNET_NAME \
--address-prefixes $SUBNET_PREFIX
```

### Create Network Security Group

```bash
az network nsg create \
--resource-group $RESOURCE_GROUP \
--name $NSG_NAME
```

### Restrict SSH Access

Allow SSH from your public IP only:

```bash
az network nsg rule create \
--resource-group $RESOURCE_GROUP \
--nsg-name $NSG_NAME \
--name AllowSSHFromMyIP \
--priority 100 \
--access Allow \
--protocol Tcp \
--direction Inbound \
--source-address-prefixes $(curl -4 -s ifconfig.me) \
--destination-port-ranges 22
```

Associate NSG:

```bash
az network vnet subnet update \
--resource-group $RESOURCE_GROUP \
--vnet-name $VNET_NAME \
--name $SUBNET_NAME \
--network-security-group $NSG_NAME
```

---

## 3. Create Log Analytics Workspace

```bash
az monitor log-analytics workspace create \
--resource-group $RESOURCE_GROUP \
--workspace-name $LOG_ANALYTICS_NAME
```

Verify:

```bash
az monitor log-analytics workspace show \
--resource-group $RESOURCE_GROUP \
--workspace-name $LOG_ANALYTICS_NAME
```

---

## 4. Create Azure Key Vault

```bash
az keyvault create \
--name $KEYVAULT_NAME \
--resource-group $RESOURCE_GROUP \
--location $LOCATION
```

Create a test secret:

```bash
az keyvault secret set \
--vault-name $KEYVAULT_NAME \
--name app-secret \
--value "hello-world"
```

---

## 5. Deploy Linux VM

Features enabled:

- Ubuntu 22.04
- Public IP
- Managed Identity
- SSH Authentication
- Managed Boot Diagnostics

```bash
az vm create \
--resource-group $RESOURCE_GROUP \
--name $VM_NAME \
--image $IMAGE \
--size $VM_SIZE \
--admin-username $ADMIN_USERNAME \
--ssh-key-values ssh/dev_vm.pub \
--assign-identity \
--public-ip-sku Standard \
--vnet-name $VNET_NAME \
--subnet $SUBNET_NAME \
--tags $TAGS
```

Retrieve public IP:

```bash
az vm show \
-g $RESOURCE_GROUP \
-n $VM_NAME \
-d \
--query publicIps \
-o tsv
```

---

## 6. Configure Managed Identity

Retrieve Principal ID:

```bash
az vm identity show \
-g $RESOURCE_GROUP \
-n $VM_NAME
```

Assign Key Vault access:

```bash
az role assignment create \
--assignee <principal-id> \
--role "Key Vault Secrets Officer" \
--scope <keyvault-resource-id>
```

---

## 7. Install Azure Monitor Agent (AMA)

```bash
az vm extension set \
--publisher Microsoft.Azure.Monitor \
--name AzureMonitorLinuxAgent \
--resource-group $RESOURCE_GROUP \
--vm-name $VM_NAME
```

---

## 8. Configure Data Collection Rules

Create Data Collection Rules (DCR) to collect:

- CPU
- Memory
- Disk
- Network
- Syslog

Associate DCR to the VM.

This enables VM Insights and advanced monitoring.

---

## 9. Enable VM Insights

VM Insights provides:

- CPU Utilisation
- Memory Utilisation
- Disk IOPS
- Disk Latency
- Network Throughput
- Process Visibility

Navigate:

```text
Azure Monitor
 → Insights
 → Virtual Machines
```

---

## 10. Onboard to Azure Arc

Install the Azure Connected Machine Agent.

Generate onboarding script:

```text
Azure Arc
 → Servers
 → Add Server
```

Run generated script on VM.

Verify:

```bash
az connectedmachine list
```

---

## 11. Validate Managed Identity

SSH into VM:

```bash
ssh -i ssh/dev_vm azureuser@<public-ip>
```

Request token:

```bash
curl \
-H Metadata:true \
"http://169.254.169.254/metadata/identity/oauth2/token?api-version=2018-02-01&resource=https://vault.azure.net"
```

A successful response confirms Managed Identity functionality.

---

## 12. Generate Test Metrics

Install stress tool:

```bash
sudo apt update
sudo apt install stress-ng -y
```

CPU Test:

```bash
stress-ng --cpu 4 --timeout 300s
```

Memory Test:

```bash
stress-ng --vm 2 --vm-bytes 2G --timeout 300s
```

Disk Test:

```bash
dd if=/dev/zero of=test.img bs=1M count=5000
```

---

## 13. Configure Alerting

Recommended Alerts:

| Metric       | Threshold          |
| ------------ | ------------------ |
| CPU          | > 80%              |
| Memory       | > 85%              |
| Disk Usage   | > 90%              |
| VM Heartbeat | Missing for 5 mins |

Configure Action Groups for email notifications.

---

## 14. Configure Cost Governance

Create monthly budget:

```text
$50/month
```

Configure alerts:

- 80% threshold
- 100% threshold

Notifications:

- Email
- Teams (optional)

---

## 15. Configure Auto Shutdown

Recommended:

```text
19:00 UTC Daily
```

This reduces unnecessary compute spend in development environments.

---

## Validation Checklist

| Validation          | Status |
| ------------------- | ------ |
| Resource Group      | ✓      |
| VNet                | ✓      |
| NSG                 | ✓      |
| VM Running          | ✓      |
| SSH Access          | ✓      |
| Managed Identity    | ✓      |
| Key Vault Access    | ✓      |
| Azure Monitor Agent | ✓      |
| VM Insights         | ✓      |
| Log Analytics       | ✓      |
| Azure Arc           | ✓      |
| Heartbeat Logs      | ✓      |
| Alerts              | ✓      |
| Budget              | ✓      |

---

# Final Outcome

Upon completion you will have:

- Secure Linux VM deployment
- SSH key-based access
- Managed Identity authentication
- Azure Key Vault integration
- Managed Boot Diagnostics
- Azure Monitor Agent
- Log Analytics Workspace
- Data Collection Rules
- VM Insights with real metrics
- Azure Arc governance and inventory
- Alerting and observability
- Budget tracking and cost governance
- Automated deployment via Azure CLI and Makefile

This implementation provides a secure, observable, and cost-controlled Azure Compute Landing Zone suitable for development, testing, and foundational cloud platform deployments.
