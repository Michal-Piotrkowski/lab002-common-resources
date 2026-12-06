# Container Apps Environment -- wspólne środowisko dla Laboratoriów 8-10.
# Tworzenie trwa ok. 10 minut, a usuwanie jeszcze dłużej, dlatego środowisko
# jest zasobem stałym (jak ACR). Laby 8-10 tylko dodają do niego aplikacje.
# Dokładany do lab002-common-resources w Laboratorium 8 (wymaga network.tf z
# lab 6a, monitoring.tf z lab 5 i acr.tf z lab 8).
variable "cae_enabled" {
  description = <<-EOT
  Czy utworzyć Container Apps Environment (profil Consumption, bez stałej
  opłaty za samo środowisko). Wyłączenie wymaga zdjęcia blokady
  prevent_destroy i wcześniejszego usunięcia aplikacji.
  EOT
  type        = bool
  default     = true
}

variable "cae_subnet_key" {
  description = "Klucz podsieci z subnets_map (snet-labs-<klucz>)"
  type        = string
  default     = "b"
}

locals {
  # Wyjątek od modułu nazw: wspólne środowisko, "shared" zamiast numeru labu
  cae_name = "cae-shared-${local.yy}"
}

# Środowisko wymaga podsieci delegowanej do Microsoft.App/environments.
# Portal deleguje sam, API (OpenTofu) nie, a kod sieci ma ignore_changes
# dla delegacji, więc ustawiamy ją poleceniem Azure CLI (idempotentnym).
resource "terraform_data" "cae_subnet_delegation" {
  count = var.cae_enabled ? 1 : 0

  triggers_replace = azurerm_subnet.labs[var.cae_subnet_key].id

  provisioner "local-exec" {
    command = join(" ", [
      "az network vnet subnet update",
      "--resource-group ${azurerm_resource_group.common["common"].name}",
      "--vnet-name ${azurerm_virtual_network.common.name}",
      "--name ${azurerm_subnet.labs[var.cae_subnet_key].name}",
      "--delegations Microsoft.App/environments",
      "--only-show-errors"
    ])
  }
}

resource "azurerm_container_app_environment" "cae" {
  count = var.cae_enabled ? 1 : 0

  name                = local.cae_name
  location            = azurerm_virtual_network.common.location
  resource_group_name = azurerm_resource_group.common["common"].name
  # Logi do wspólnego workspace z Laboratorium 5
  logs_destination           = "log-analytics"
  log_analytics_workspace_id = azurerm_log_analytics_workspace.common.id
  infrastructure_subnet_id   = azurerm_subnet.labs[var.cae_subnet_key].id
  # Dostęp z internetu (zewnętrzny ingress aplikacji)
  internal_load_balancer_enabled = false
  tags                           = local.project_tags

  workload_profile {
    # Dla typu Consumption nazwa musi być "Consumption"
    name                  = "Consumption"
    workload_profile_type = "Consumption"
  }

  depends_on = [terraform_data.cae_subnet_delegation]

  # Ochrona przed przypadkowym usunięciem (usuwanie trwa bardzo długo)
  lifecycle {
    prevent_destroy = true
  }
}

output "cae_name" {
  description = "Nazwa środowiska (null, gdy cae_enabled = false)"
  value       = try(azurerm_container_app_environment.cae[0].name, null)
}

output "cae_id" {
  description = "Id środowiska (null, gdy cae_enabled = false)"
  value       = try(azurerm_container_app_environment.cae[0].id, null)
}
