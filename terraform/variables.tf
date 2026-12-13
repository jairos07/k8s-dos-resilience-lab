# URL de la API de Proxmox
variable "proxmox_endpoint" {
  description = "URL de la API de Proxmox, ej: https://192.168.1.100:8006/"
  type        = string
}

# Token de API: sensitive = true evita que Terraform lo muestre en pantalla
variable "proxmox_api_token" {
  description = "Token en formato usuario@realm!id=secreto"
  type        = string
  sensitive   = true
}
