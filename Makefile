# export all variables defined in it
-include .env.local
export

.PHONY: print-env help check-cli source-env rg-create vnet-create nsg-create lgw-create kv-create create-role-assignment store-test-key fetch-test-key \
	    generate-ssh-key create-vm connect-vm install-monitoring-agent show-identity fetch-token-kvm arc-connect-vm cleanup \
		login-az show-account check-diagnostics-status assign-kvm-access dcr-config-rule check-dcr-list check-ama-health enable-vm-insights arc-vm-list
		
		

# Colors for output
YELLOW := \033[0;33m
GREEN  := \033[0;32m
RED    := \033[0;31m
NC     := \033[0m


# variables
LOCATION := "${LOCATION}"
RESOURCE_GROUP := "${RESOURCE_GROUP}"
VNET_NAME := "${VNET_NAME}"
VNET_CIDR := "${VNET_CIDR}"
SUBNET_NAME := "${SUBNET_NAME}"
SUBNET_PREFIX := "${SUBNET_PREFIX}"
NSG_NAME := "${NSG_NAME}"
VM_NAME := "${VM_NAME}"
VM_SIZE := "${VM_SIZE}"
IMAGE := "${IMAGE}"
ADMIN_USERNAME := "${ADMIN_USERNAME}"
LOCAL_IP := ${LOCAL_IP}
LOG_ANALYTICS := "${LOG_ANALYTICS}"
KEY_VAULT_NAME := "${KEY_VAULT_NAME}"
KEY_VAULT_OFFICER_ROLE := "${KEY_VAULT_OFFICER_ROLE}"
KEYPAIR_DIR := "${KEYPAIR_DIR}"
REPORT_DIR := "${REPORT_DIR}"
BUDGET_AMOUNT := "${BUDGET_AMOUNT}"
TAGS := "${TAGS}"

# Load .env variables if .env.local file exists (Alternatively, you can load .env or other .env.* files as needed)
# ifneq (,$(wildcard ./.env.local))
# 	include .env.local
# 	export $(shell sed 's/=.*//' ./.env.local)
# endif


# Default target
help: ## Show available commands
	@echo "Available commands:"
	@awk 'BEGIN {FS = ":.*## "}; /^[a-zA-Z0-9_.-]+:.*##/ {printf "\033[36m%-20s\033[0m %s\n", $$1, $$2}' $(MAKEFILE_LIST)


# ═══════════════════════════════════════════════════════════════
# Print Environment Variables (for debugging)
# ═══════════════════════════════════════════════════════════════
print-env: ## Print all environment variables (for debugging)
	@echo "$(YELLOW)Current Environment Variables:$(NC)"
	@env | grep -E '^(LOCATION|RESOURCE_GROUP|VNET_NAME|VNET_CIDR|SUBNET_NAME|SUBNET_PREFIX|NSG_NAME|VM_NAME|VM_SIZE|IMAGE|ADMIN_USERNAME|LOCAL_IP|LOG_ANALYTICS|KEY_VAULT_NAME|KEY_VAULT_OFFICER_ROLE|KEYPAIR_DIR |REPORT_DIR|BUDGET_AMOUNT|TAGS)=' || echo "No relevant environment variables found."


check-cli: ## Check if Azure CLI is installed
	@az version -o table || (echo "$(RED)Azure CLI is not installed. Please install it to proceed.$(NC)" && exit 1)

login-az: ## Login to azure & Select Subscription
	@az login

show-account: ## List Existing Azure Subscriptions
	@az account show -o table

source-env: ## Load env vars — usage: eval $(make source-env)
	@echo "$(GREEN)Loading environment variables from .env.local...$(NC)"
	@grep -v '^\s*#' .env.local | grep -v '^\s*$$' | sed 's/^/export /' && echo "$(GREEN)Environment variables loaded successfully.$(NC)" || (echo "$(RED)Failed to load environment variables.$(NC)" && exit 1)
	
generate-ssh-key: ## Generate Local SSH key pair for VM access
	@echo "$(GREEN)Generating SSH key pair in directory: $(KEYPAIR_DIR)...$(NC)"
	@ssh-keygen -t ed25519 -f $(KEYPAIR_DIR)/dev-vm -C "ldz-vm-key" || (echo "$(RED)Failed to generate SSH key pair.$(NC)" && exit 1)
	@chmod 600 $(KEYPAIR_DIR)/dev-vm
	@echo "$(GREEN)SSH key pair generated successfully. Private Key: $(KEYPAIR_DIR)/dev-vm, Public Key: $(KEYPAIR_DIR)/dev-vm.pub$(NC)"

rg-create: ## Create Resource Group
	@echo "$(GREEN)Creating Resource Group: $(RESOURCE_GROUP) in $(LOCATION)...$(NC)"
	@az group create --name $(RESOURCE_GROUP) --location $(LOCATION) --tags $(TAGS) -o table

vnet-create: ## Create Virtual Network and Subnet
	@echo "$(GREEN)Creating Virtual Network: $(VNET_NAME) with CIDR: $(VNET_CIDR)...$(NC)"
	@az network vnet create --resource-group $(RESOURCE_GROUP) --name $(VNET_NAME) --address-prefixes $(VNET_CIDR) --location $(LOCATION) -o table

	@echo "$(GREEN)Creating Subnet: $(SUBNET_NAME) with prefix: $(SUBNET_PREFIX)...$(NC)"
	@az network vnet subnet create --resource-group $(RESOURCE_GROUP) --vnet-name $(VNET_NAME) --name $(SUBNET_NAME) --address-prefixes $(SUBNET_PREFIX) -o table

nsg-create: ## Create Network Security Group
	@echo "$(GREEN)Creating Network Security Group: $(NSG_NAME) in Resource Group: $(RESOURCE_GROUP)...$(NC)"
	@az network nsg create --resource-group $(RESOURCE_GROUP) --name $(NSG_NAME) --location $(LOCATION) -o table

	@echo "$(GREEN)Creating NSG Rule to allow SSH from local IP: $(LOCAL_IP)...$(NC)"
	@az network nsg rule create --resource-group $(RESOURCE_GROUP) --nsg-name $(NSG_NAME) --name AllowSSHFromLocalIP --priority 100 --source-address-prefixes $(LOCAL_IP) --destination-port-ranges 22 --access Allow --protocol Tcp -o table

	@echo "$(GREEN)Associating NSG: $(NSG_NAME) with Subnet: $(SUBNET_NAME)...$(NC)"
	@az network vnet subnet update --resource-group $(RESOURCE_GROUP) --vnet-name $(VNET_NAME) --name $(SUBNET_NAME) --network-security-group $(NSG_NAME) -o table

lgw-create: ## Create Log Analytics Workspace
	@echo "$(GREEN)Creating Log Analytics Workspace: $(LOG_ANALYTICS) in Resource Group: $(RESOURCE_GROUP)...$(NC)"
	@az monitor log-analytics workspace create --resource-group $(RESOURCE_GROUP) --workspace-name $(LOG_ANALYTICS) --location $(LOCATION) -o table

	@echo "$(GREEN)Retrieving Log Analytics Workspace ID and Key...$(NC)"
	@WORKSPACE_ID=$$(az monitor log-analytics workspace show --resource-group $(RESOURCE_GROUP) --workspace-name $(LOG_ANALYTICS) --query customerId -o tsv); \
	 WORKSPACE_KEY=$$(az monitor log-analytics workspace get-shared-keys --resource-group $(RESOURCE_GROUP) --workspace-name $(LOG_ANALYTICS) --query primarySharedKey -o tsv); \
	 echo "$(GREEN)Log Analytics Workspace ID: $$WORKSPACE_ID$(NC)"; \
	 echo "$(GREEN)Log Analytics Workspace Key: $$WORKSPACE_KEY$(NC)"

kv-create: ## Create Key Vault
	@echo "$(GREEN)Creating Key Vault: $(KEY_VAULT_NAME) in Resource Group: $(RESOURCE_GROUP)...$(NC)"
	@az keyvault create --resource-group $(RESOURCE_GROUP) --name $(KEY_VAULT_NAME) --location $(LOCATION) -o table

create-role-assignment: ## Create Role Assignment for Key Vault Officer
	@echo "$(GREEN)Creating Role Assignment...$(NC)"
	@USER_ID=$$(az ad signed-in-user show --query id -o tsv); \
	 KV_SCOPE=$$(az keyvault show --name $(KEY_VAULT_NAME) --resource-group $(RESOURCE_GROUP) --query id -o tsv); \
	 az role assignment create --assignee "$$USER_ID" --role "$(KEY_VAULT_OFFICER_ROLE)" --scope "$$KV_SCOPE" -o table
	@echo "$(YELLOW)Waiting 60s for RBAC propagation...$(NC)"
	@sleep 60
	@echo "$(GREEN)Role assignment ready.$(NC)"

store-test-key: ## Store a test secret in Key Vault
	@echo "$(GREEN)Storing test secret in Key Vault: $(KEY_VAULT_NAME)...$(NC)"
	@az keyvault secret set --vault-name $(KEY_VAULT_NAME) --name "TestSecret" --value "ThisIsATestSecretValue" -o table

fetch-test-key: ## Retrieve the test secret from Key Vault
	@echo "$(GREEN)Retrieving test secret from Key Vault: $(KEY_VAULT_NAME)...$(NC)"
	@az keyvault secret show --vault-name $(KEY_VAULT_NAME) --name "TestSecret" --query value -o tsv


create-vm: ## Create Virtual Machine
	@echo "$(GREEN)Creating Virtual Machine: $(VM_NAME) in Resource Group: $(RESOURCE_GROUP)...$(NC)"
	@az vm create \
		--resource-group $(RESOURCE_GROUP) \
		--name $(VM_NAME) \
		--image $(IMAGE) \
		--size $(VM_SIZE) \
		--admin-username $(ADMIN_USERNAME) \
		--ssh-key-values $(KEYPAIR_DIR)/dev-vm.pub \
		--boot-diagnostics-storage "" \
		--assign-identity \
		--public-ip-sku Standard \
		--vnet-name $(VNET_NAME) \
		--subnet $(SUBNET_NAME) \
		--location $(LOCATION) \
		--tags $(TAGS) \
		-o table
	@echo "$(GREEN)Virtual Machine created successfully: $(VM_NAME)$(NC)"
	@echo "$(GREEN)Retrieving VM public IP address...$(NC)"
	@mkdir -p $(REPORT_DIR)
	@PUBLIC_IP=$$(az vm list-ip-addresses \
		--resource-group $(RESOURCE_GROUP) \
		--name $(VM_NAME) \
		--query "[0].virtualMachine.network.publicIpAddresses[0].ipAddress" \
		-o tsv); \
	 echo "$$PUBLIC_IP" > $(REPORT_DIR)/vm_public_ip.txt; \
	 echo "$(GREEN)VM Public IP: $$PUBLIC_IP — saved to $(REPORT_DIR)/vm_public_ip.txt$(NC)"

check-diagnostics-status: ## Check Boot Diagnostics Status on existing VM
	@echo "$(GREEN)Checking Boot Diagnostics Status on $(VM_NAME) ......$(NC)"
	@az vm show -g $(RESOURCE_GROUP) -n $(VM_NAME) --query diagnosticsProfile.bootDiagnostics -o table

connect-vm: ## Connect to the VM using SSH
	@echo "$(GREEN)Connecting to VM: $(VM_NAME) using SSH...$(NC)"
	@ssh -i $(KEYPAIR_DIR)/dev-vm $(ADMIN_USERNAME)@$(shell cat $(REPORT_DIR)/vm_public_ip.txt) || (echo "$(RED)Failed to connect to VM.$(NC)" && exit 1)


show-identity: ## Show the Managed Identity details of the VM
	@echo "$(GREEN)Retrieving Managed Identity Details for VM: $(VM_NAME)...$(NC)"
	@az vm show --resource-group $(RESOURCE_GROUP) --name $(VM_NAME) --query identity -o json | jq -r '"Principal ID: \(.principalId)\nTenant ID: \(.tenantId)\nType: \(.type)"'
	
assign-kvm-access: ## Assign Key Vault Access to System Managed Identity to fetch Token, Secrets,Certificates
	@echo "$(GREEN) Assign Secret User role to the VM's Managed Identity on the Key Vault...$(NC)"
	@az role assignment create --assignee "$(shell az vm show --resource-group $(RESOURCE_GROUP) --name $(VM_NAME) --query identity.principalId -o tsv)" --role "Key Vault Secrets User" --scope "$(shell az keyvault show --name $(KEY_VAULT_NAME) --query id -o tsv)" -o table

fetch-token-kvm: ## Validate metadata service access from the VM
	@echo "$(GREEN)Validating access to Azure Instance Metadata Service from VM: $(VM_NAME)...$(NC)"
	@ssh -i $(KEYPAIR_DIR)/dev-vm $(ADMIN_USERNAME)@$(shell cat $(REPORT_DIR)/vm_public_ip.txt) "curl -H 'Metadata:true' 'http://169.254.169.254/metadata/identity/oauth2/token?api-version=2018-02-01&resource=https://vault.azure.net/'" || (echo "$(RED)Failed to validate metadata service access.$(NC)" && exit 1)	

install-monitoring-agent: ## Install Azure Monitor Agent and link to Log Analytics via DCR
	@echo "$(GREEN)Installing Azure Monitor Agent on VM: $(VM_NAME)...$(NC)"
	@az vm extension set \
		--resource-group $(RESOURCE_GROUP) \
		--vm-name $(VM_NAME) \
		--name AzureMonitorLinuxAgent \
		--publisher Microsoft.Azure.Monitor \
		--version 1.29 \
		--enable-auto-upgrade true \
		-o table

dcr-config-rule: ## Create & Associate DCR with Workspace
	@echo "$(GREEN)Creating Data Collection Rule and linking to VM...$(NC)"
	@WORKSPACE_ID=$$(az monitor log-analytics workspace show \
		--resource-group $(RESOURCE_GROUP) \
		--workspace-name $(LOG_ANALYTICS) \
		--query id -o tsv); \
	 VM_ID=$$(az vm show \
		--resource-group $(RESOURCE_GROUP) \
		--name $(VM_NAME) \
		--query id -o tsv); \
	 sed "s|__WORKSPACE_ID__|$$WORKSPACE_ID|g; s|__LOCATION__|$(LOCATION)|g" dcr-config.json > /tmp/dcr-rendered.json; \
	 DCR_ID=$$(az monitor data-collection rule create \
		--resource-group $(RESOURCE_GROUP) \
		--name "dcr-$(VM_NAME)" \
		--rule-file /tmp/dcr-rendered.json \
		--query id -o tsv); \
	 az monitor data-collection rule association create \
		--name "dcra-$(VM_NAME)" \
		--resource "$$VM_ID" \
		--data-collection-rule-id "$$DCR_ID" \
		-o table
	@echo "$(GREEN)Azure Monitor Agent installed and DCR linked to $(VM_NAME)$(NC)"

check-ama-health: ## Check Azure Monitor Agent extension health on VM
	@echo "$(GREEN)Checking Azure Monitor Agent health on VM: $(VM_NAME)...$(NC)"
	@az vm extension show \
		--resource-group $(RESOURCE_GROUP) \
		--vm-name $(VM_NAME) \
		--name AzureMonitorLinuxAgent \
		--query "{state:provisioningState, version:typeHandlerVersion}" \
		-o table

check-dcr-list: ## List Data Collection Rule associations on VM
	@echo "$(GREEN)Listing DCR associations on VM: $(VM_NAME)...$(NC)"
	@VM_ID=$$(az vm show \
		--resource-group $(RESOURCE_GROUP) \
		--name $(VM_NAME) \
		--query id -o tsv); \
	 az monitor data-collection rule association list \
		--resource "$$VM_ID" \
		--query "[].{Name:name, DCR:dataCollectionRuleId}" \
		-o table

enable-vm-insights: ## Enable VM Insights on Azure Monitor (CPU, Memory, Disk, Network, Processes) -> Use Azure Portal Instead
	@echo "$(GREEN)Enabling VM Insights on VM: $(VM_NAME)...$(NC)"
	@WORKSPACE_ID=$$(az monitor log-analytics workspace show \
		--resource-group $(RESOURCE_GROUP) \
		--workspace-name $(LOG_ANALYTICS) \
		--query customerId -o tsv); \
	 az vm insights enable \
		--resource-group $(RESOURCE_GROUP) \
		--name $(VM_NAME) \
		--workspace "$$WORKSPACE_ID"
	@echo "$(GREEN)VM Insights enabled on $(VM_NAME). Allow 5-10 mins for data to appear in Azure Monitor.$(NC)"



arc-connect-vm: ## Generate Arc onboarding script and copy to VM (Need - az extension add --name connectedmachine)
	@echo "$(GREEN)Preparing Arc onboarding script for VM: $(VM_NAME)...$(NC)"
	@SUBSCRIPTION_ID=$$(az account show --query id -o tsv); \
	TENANT_ID=$$(az account show --query tenantId -o tsv); \
	SERVICE_PRINCIPAL_ID=$$(az ad sp create-for-rbac \
		--name "arc-onboard-$(VM_NAME)" \
		--role "Azure Connected Machine Onboarding" \
		--scopes "/subscriptions/$$SUBSCRIPTION_ID/resourceGroups/$(RESOURCE_GROUP)" \
		--query appId -o tsv); \
	SERVICE_PRINCIPAL_SECRET=$$(az ad sp credential reset \
		--id "$$SERVICE_PRINCIPAL_ID" \
		--query password -o tsv); \
	PUBLIC_IP=$$(cat $(REPORT_DIR)/vm_public_ip.txt); \
	cat > $(REPORT_DIR)/arc-onboard.sh << 'ARCEOF'
	#!/bin/bash
	set -e

	# Credentials
	export subscriptionId="$$SUBSCRIPTION_ID"
	export tenantId="$$TENANT_ID"
	export resourceGroup="$(RESOURCE_GROUP)"
	export location="$(LOCATION)"
	export cloud="AzureCloud"
	export correlationId="$$(uuidgen)"
	export authType="principal"
	export servicePrincipalClientId="$$SERVICE_PRINCIPAL_ID"
	export servicePrincipalClientSecret="$$SERVICE_PRINCIPAL_SECRET"

	# Step 1 — set Arc test flag to bypass Azure VM detection
	export MSFT_ARC_TEST=true
	sudo systemctl set-environment MSFT_ARC_TEST=true

	# Step 2 — stop and disable Azure VM Guest Agent
	sudo systemctl stop walinuxagent
	sudo systemctl disable walinuxagent

	# Step 3 — block Azure IMDS endpoint
	sudo ufw --force enable
	sudo ufw deny out from any to 169.254.169.254
	sudo ufw default allow incoming

	# Step 4 — download and install azcmagent
	LINUX_INSTALL_SCRIPT="/tmp/install_linux_azcmagent.sh"
	if [ -f "$$LINUX_INSTALL_SCRIPT" ]; then rm -f "$$LINUX_INSTALL_SCRIPT"; fi
	output=$$(wget https://gbl.his.arc.azure.com/azcmagent-linux -O "$$LINUX_INSTALL_SCRIPT" 2>&1)
	if [ $$? != 0 ]; then
	wget -qO- --method=PUT \
		--body-data="{\"subscriptionId\":\"$$subscriptionId\",\"resourceGroup\":\"$$resourceGroup\",\"tenantId\":\"$$tenantId\",\"location\":\"$$location\",\"correlationId\":\"$$correlationId\",\"authType\":\"$$authType\",\"operation\":\"onboarding\",\"messageType\":\"DownloadScriptFailed\",\"message\":\"$$output\"}" \
		"https://gbl.his.arc.azure.com/log" &> /dev/null || true
	fi
	echo "$$output"
	bash "$$LINUX_INSTALL_SCRIPT"
	sleep 5

	# Step 5 — connect to Arc
	sudo azcmagent connect \
	--resource-group "$$resourceGroup" \
	--tenant-id "$$tenantId" \
	--location "$$location" \
	--subscription-id "$$subscriptionId" \
	--cloud "$$cloud" \
	--tags "$(TAGS)" \
	--correlation-id "$$correlationId"
	ARCEOF
	@echo "$(GREEN)Copying onboarding script to VM...$(NC)"
	@PUBLIC_IP=$$(cat $(REPORT_DIR)/vm_public_ip.txt); \
	scp -i $(KEYPAIR_DIR)/id_rsa \
		-o StrictHostKeyChecking=no \
		$(REPORT_DIR)/arc-onboard.sh \
		$(ADMIN_USERNAME)@$$PUBLIC_IP:~/arc-onboard.sh
	@echo "$(GREEN)Running Arc onboarding on VM...$(NC)"
	@PUBLIC_IP=$$(cat $(REPORT_DIR)/vm_public_ip.txt); \
	ssh -i $(KEYPAIR_DIR)/id_rsa \
		-o StrictHostKeyChecking=no \
		$(ADMIN_USERNAME)@$$PUBLIC_IP \
		"sudo bash ~/arc-onboard.sh"
	@rm -f $(REPORT_DIR)/arc-onboard.sh
	@echo "$(YELLOW)Onboarding script deleted for security.$(NC)"
	@echo "$(GREEN)Arc onboarding complete on $(VM_NAME)$(NC)"


arc-vm-list: ## List all device managed by ARC
	@echo "$(GREEN)ARC enabled VM Available: $(RESOURCE_GROUP)...$(NC)"
	@az connectedmachine list -g $(RESOURCE_GROUP) -o json


# Alerting -> Action Group for email notification -> CPU, Memory, HeartBeat
# Budget Controls 
# AutoShutdown



cleanup: ## Clean up all resources created
	@echo "$(GREEN)Cleaning up resources in Resource Group: $(RESOURCE_GROUP)...$(NC)"
	@az group delete --name $(RESOURCE_GROUP) --yes --no-wait || (echo "$(RED)Failed to delete resource group. Please check Azure Portal.$(NC)" && exit 1)



