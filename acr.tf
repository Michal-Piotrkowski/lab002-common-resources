# Azure Container Registry -- wspólny rejestr obrazów (Laboratorium 8 i 9).
# SKU Basic ma stały koszt dzienny, dlatego po zakończeniu Laboratoriów 8 i 9
# rejestr usuwa się (acr_enabled = false).
# Dokładany do lab002-common-resources w Laboratorium 8; zmienne w
# terraform.auto.tfvars.
variable "acr_enabled" {
  description = <<-EOT
  Czy utworzyć Azure Container Registry (SKU Basic, stały koszt dzienny).
  Domyślnie włączone na czas Laboratorium 8 i 9. Wyłączenie wymaga zdjęcia
  blokady prevent_destroy.
  EOT
  type        = bool
  default     = true
}

variable "acr_admin_enabled" {
  description = <<-EOT
  Konto administratora ACR (login/hasło). Domyślnie wyłączone -- push przez
  `az acr login`, pull przez tożsamość z rolą AcrPull. Włącz tylko dla
  workflow GitHub Actions z Laboratorium 9, który loguje się do rejestru
  loginem i hasłem (konto studenckie nie pozwala utworzyć Service Principal).
  EOT
  type        = bool
  default     = false
}

variable "acr_replication_enabled" {
  description = <<-EOT
  Opcjonalna replikacja geograficzna ACR do regionów z acr_replica_locations.
  Wymaga SKU Premium, które jest wielokrotnie droższe od Basic, a każda
  replika jest rozliczana osobno. Włącz tylko wtedy, gdy replikacja jest
  potrzebna; wyłączenie usuwa repliki i wraca do Basic.
  EOT
  type        = bool
  default     = false
}

variable "acr_replica_locations" {
  description = "Regiony replik ACR (tylko przy acr_replication_enabled)"
  type        = list(string)
  default     = []
}

locals {
  acr_replicas = (
    var.acr_replication_enabled ? toset(var.acr_replica_locations) : toset([])
  )
}

resource "azurerm_container_registry" "common" {
  count = var.acr_enabled ? 1 : 0

  name                = local.common.cr # globalnie unikalna, litery i cyfry
  resource_group_name = azurerm_resource_group.common["common"].name
  location            = azurerm_resource_group.common["common"].location
  # Premium tylko przy włączonej replikacji (znacznie wyższy koszt dzienny)
  sku = length(local.acr_replicas) > 0 ? "Premium" : "Basic"
  # Domyślnie bez konta administratora: push przez `az acr login` (Entra ID),
  # pull przez tożsamość zarządzaną z rolą AcrPull; admin tylko dla CI (lab 9)
  admin_enabled = var.acr_admin_enabled

  dynamic "georeplications" {
    for_each = local.acr_replicas
    content {
      location                = georeplications.value
      zone_redundancy_enabled = false
      # true: ruch do najbliższej repliki pod wspólnym adresem rejestru
      global_endpoint_routing_enabled = true
      tags                            = local.project_tags
    }
  }

  # Ochrona przed przypadkowym usunięciem rejestru z obrazami
  # (np. przy acr_enabled = false)
  lifecycle {
    prevent_destroy = true
  }

  tags = local.project_tags
}

# Tożsamość zarządzana (user-assigned managed identity) do pobierania obrazów
# z ACR. Bezpłatna; aplikacje w labach (np. Container Apps) tylko ją przypisują.
resource "azurerm_user_assigned_identity" "acr_pull" {
  name                = local.common.id_pull
  location            = azurerm_resource_group.common["common"].location
  resource_group_name = azurerm_resource_group.common["common"].name

  tags = local.project_tags
}

resource "azurerm_role_assignment" "acr_pull" {
  count = var.acr_enabled ? 1 : 0

  scope                = azurerm_container_registry.common[0].id
  role_definition_name = "AcrPull"
  principal_id         = azurerm_user_assigned_identity.acr_pull.principal_id
}

output "acr_login_server" {
  description = "Adres rejestru ACR (null, gdy acr_enabled = false)"
  value       = try(azurerm_container_registry.common[0].login_server, null)
}

output "acr_replica_locations" {
  description = "Regiony replik ACR (pusta lista, gdy replikacja wyłączona)"
  value       = sort(tolist(local.acr_replicas))
}

output "acr_pull_identity_id" {
  description = "Id tożsamości zarządzanej z rolą AcrPull"
  value       = azurerm_user_assigned_identity.acr_pull.id
}

# Pobieranie obrazów z ACR przez te same osoby, które mają dostęp do galerii
# (gallery_reader_ids z students.auto.tfvars). Zmienna jest zadeklarowana
# w gallery.tf (dodatek z Laboratorium 7), więc bez tego pliku ten zasób nie
# przejdzie walidacji. Domyślnie lista jest pusta.
resource "azurerm_role_assignment" "acr_pull_students" {
  for_each = var.acr_enabled ? var.gallery_reader_ids : toset([])

  scope                = azurerm_container_registry.common[0].id
  role_definition_name = "AcrPull"
  principal_id         = each.value
}
