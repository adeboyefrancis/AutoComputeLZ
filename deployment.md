# Build a Secure, Standardised Compute Landing Zone Using Azureb CLI + Governance Controls

Design and deploy a **production-ready compute environment** using Azure CLI that enforces:

- Standardised networking
- Secure VM provisioning
- Azure Arc governance patterns
- Logging & monitoring
- Cost controls
- Automation-first workflows (Makefile optional)

# Azure Documentation Reference

- [Microsoft Documentation](<(https://learn.microsoft.com/en-us/azure/?product=popular)>)
- [az group](https://learn.microsoft.com/en-us/cli/azure/group)
- [az network vnet](https://learn.microsoft.com/en-us/cli/azure/network)
- [az network nsg](https://learn.microsoft.com/en-us/cli/azure/network/nsg)
- [az vm](https://learn.microsoft.com/en-us/cli/azure/vm)
- [az monitor](https://learn.microsoft.com/en-us/cli/azure/monitor)
- [az policy](https://learn.microsoft.com/en-us/cli/azure/policy)
- [az tag](https://learn.microsoft.com/en-us/cli/azure/tag)

# Prerequisites

- Azure Subscription with appropriate permissions
- Azure CLI installed and configured
- Optional: Makefile for automation

# Set Enviroment Variables

```bash
export RESOURCE_GROUP="......"
export LOCATION="......"
export VNET_NAME="......."
export SUBNET_NAME="......"
export NSG_NAME="........"
export VNET_ADDRESS_PREFIX="......"
export SUBNET_PREFIX="......."
export VM_NAME="......."
export VM_SIZE="....."
export IMAGE="......"
export ADMIN_USERNAME="...."
export TAGS="Owner= F A" "Project=CRLabs" "Contact=adeboye.francis@icloud.com" "Environment=Development" "CostCenter=CloudOps"
```

# 1️⃣ Create a Production-Ready Resource Group

`az group create -n $RESOURCE_GROUP -l $LOCATION --tags $TAGS`

`az group show -n $RESOURCE_GROUP -o table` # Verify Resource Group Created

# 2️⃣ Build a Secure Virtual Network (Vnet + Subnet + NSG)

- Allow SSH from your IP only
- Deny all inbound by default

```bash
# Create Vnet
az network vnet create -g $RESOURCE_GROUP -n $VNET_NAME --address-prefix $VNET_ADDRESS_PREFIX --location $LOCATION --tags $TAGS

# Create Subnet
az network vnet subnet create -g $RESOURCE_GROUP -n $SUBNET_NAME --vnet-name $VNET_NAME --address-prefix $SUBNET_PREFIX

# Create NSG
az network nsg create -g $RESOURCE_GROUP -n $NSG_NAME --location $LOCATION

# Create Inbound Rule for SSH Access
az network nsg rule create -g $RESOURCE_GROUP --nsg-name $NSG_NAME \
-n Allow-SSH-From-MyIP --priority 100 --access Allow --protocol Tcp --direction Inbound \
--source-address-prefixes $(curl -4 -s ifconfig.me) --destination-port-ranges 22

# Associate NSG with Subnet
az network vnet subnet update -g $RESOURCE_GROUP --vnet-name $VNET_NAME \
--name $SUBNET_NAME \
--network-security-group $NSG_NAME

# Verify Output
az network vnet subnet show -g $RESOURCE_GROUP --vnet-name $VNET_NAME \
--name $SUBNET_NAME -o table
```

# 3️⃣ Deploy a Linux VM with Enterprise Controls

- Ubuntu 22.04
- Managed Identity enabled
- Boot diagnostics to a storage account
- Log Analytics agent installed
- Tags applied
- SSH keys generated automatically

```bash
# Create Log Analytics workspace
az monitor log-analytics workspace create -g $RESOURCE_GROUP -n crl-log-analytics

# Get Workspace ID and Key
WORKSPACE_ID=$(az monitor log-analytics workspace show -g $RESOURCE_GROUP -n crl-log-analytics --query customerId -o tsv)
WORKSPACE_KEY=$(az monitor log-analytics workspace get-shared-keys -g $RESOURCE_GROUP -n crl-log-analytics --query primarySharedKey -o tsv)

# Create VM with Managed Identity and Boot Diagnostics
az vm create -g $RESOURCE_GROUP -n $VM_NAME --image $IMAGE --size $VM_SIZE \
--admin-username $ADMIN_USERNAME --generate-ssh-keys \
--vnet-name $VNET_NAME --subnet $SUBNET_NAME \
--boot-diagnostics-storage $STORAGE_ACCOUNT_NAME \
--assign-identity \
--tags $TAGS

# Install Log Analytics Agent on VM
az vm extension set -g $RESOURCE_GROUP --vm-name $VM_NAME \
--name OmsAgentForLinux --publisher Microsoft.EnterpriseCloud.Monitoring \
--version 1.13 --protected-settings "{\"workspaceId\":\"$WORKSPACE_ID\",\"workspaceKey\":\"$WORKSPACE_KEY\"}"
```
