# Azure Compute Gallery -- galeria i definicja obrazu bazowego (bezpłatne). Wersje obrazów
# budowane są Packerem w Laboratorium 7a; płaci się tylko za przechowywanie wersji.
# Dokładana do lab002-common-resources w Laboratorium 7a; obraz używany jest w Laboratorium 7c.
resource "azurerm_shared_image_gallery" "common" {
  name                = local.common.gallery # tylko litery, cyfry, _ i .
  resource_group_name = azurerm_resource_group.common["common"].name
  location            = azurerm_resource_group.common["common"].location
  description         = "Galeria obrazów VM dla labów ${local.year}"

  # Direct shared gallery (podgląd): uprawnienia "Groups" ustawia się tylko przy tworzeniu galerii,
  # więc zmiana var.share_gallery_with_tenant odtwarza galerię razem z obrazami.
  dynamic "sharing" {
    for_each = var.share_gallery_with_tenant ? [1] : []
    content {
      permission = "Groups"
    }
  }

  tags = local.project_tags
}

resource "azurerm_shared_image" "base" {
  name                = local.common.image_base
  gallery_name        = azurerm_shared_image_gallery.common.name
  resource_group_name = azurerm_resource_group.common["common"].name
  location            = azurerm_resource_group.common["common"].location
  os_type             = "Linux"
  hyper_v_generation  = "V2" # jak obraz źródłowy Packera (Debian 13, generacja 2)

  identifier {
    publisher = local.course
    offer     = "debian13"
    sku       = "base"
  }

  tags = local.project_tags
}

variable "share_gallery_with_tenant" {
  description = "Udostępnić galerię całemu tenantowi (direct shared gallery, podgląd; odtwarza galerię)"
  type        = bool
  default     = false
}

variable "gallery_tenant_id" {
  description = "Identyfikator tenanta Entra ID, któremu udostępniana jest galeria ćwiczeniowa"
  type        = string
  default     = "5cf2acf2-acb4-4f1d-8076-6eda3f181eed"
}

# Opcjonalne udostępnienie galerii (rola Reader na poziomie galerii) w obrębie tenanta:
# identyfikatory obiektów (object id) użytkowników lub grup Entra ID, np. grupy studentów.
# Domyślnie pusta lista: galeria jest dostępna tylko dla właściciela subskrypcji.
variable "gallery_reader_ids" {
  description = "Object ID użytkowników lub grup Entra ID z rolą Reader na galerii obrazów"
  type        = set(string)
  default     = []
}

resource "azurerm_role_assignment" "gallery_reader" {
  for_each = var.gallery_reader_ids

  scope                = azurerm_shared_image_gallery.common.id
  role_definition_name = "Reader"
  principal_id         = each.value
}

# Udostępnienie galerii tenantowi: provider azurerm nie ma zasobu dla listy odbiorców, więc
# wywoływane jest Azure CLI (wymaga az login i włączonego podglądu direct shared gallery).
resource "terraform_data" "gallery_tenant_share" {
  count = var.share_gallery_with_tenant ? 1 : 0

  triggers_replace = [azurerm_shared_image_gallery.common.id, var.gallery_tenant_id]

  provisioner "local-exec" {
    command = join(" ", [
      "az sig share add",
      "--resource-group ${azurerm_shared_image_gallery.common.resource_group_name}",
      "--gallery-name ${azurerm_shared_image_gallery.common.name}",
      "--tenant-ids ${var.gallery_tenant_id}",
    ])
  }
}

output "gallery" {
  description = "Galeria obrazów i definicja obrazu bazowego"
  value = {
    name   = azurerm_shared_image_gallery.common.name
    images = [azurerm_shared_image.base.name]
  }
}
