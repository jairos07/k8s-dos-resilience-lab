# Configuración general de Terraform
terraform {
  # Plugins ("providers") que necesita este proyecto
  required_providers {
    proxmox = {
      # Provider de la comunidad para Proxmox: el más usado y mantenido
      source = "bpg/proxmox"
    }
  }
}

# Conexión con la API de Proxmox
provider "proxmox" {
  # Dirección de Proxmox (se define en terraform.tfvars)
  endpoint  = var.proxmox_endpoint
  # Token de API del usuario terraform@pve (se define en terraform.tfvars)
  api_token = var.proxmox_api_token
  # Aceptar el certificado autofirmado de Proxmox (normal en un homelab)
  insecure  = true
}
