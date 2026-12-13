# ---------- Conexión con Proxmox ----------

# URL de la API de Proxmox
variable "proxmox_endpoint" {
  description = "URL de la API de Proxmox"
  type        = string
}

# Token de API: sensitive = true evita que Terraform lo muestre en pantalla
variable "proxmox_api_token" {
  description = "Token en formato usuario@realm!id=secreto"
  type        = string
  sensitive   = true
}

# ---------- Datos del homelab ----------

# Nombre del nodo de Proxmox donde se crean las VMs
variable "nodo_proxmox" {
  type    = string
  default = "pve"
}

# ID de la plantilla cloud-init que vamos a clonar
variable "plantilla_id" {
  type    = number
  default = 9000
}

# Almacenamiento donde se guardan los discos de las VMs
variable "datastore" {
  type    = string
  default = "Storage"
}

# Puerta de enlace (router) de la LAN, también usada como DNS
variable "gateway" {
  type    = string
  default = "192.168.1.1"
}

# Ruta de tu clave SSH pública (se inyecta en las VMs para entrar sin contraseña)
variable "ssh_public_key_path" {
  type    = string
  default = "~/.ssh/id_ed25519.pub"
}

# ---------- VMs del laboratorio ----------

# Mapa con las VMs a crear: nombre => sus características
# Para añadir o quitar una VM basta con editar esta lista
variable "vms" {
  type = map(object({
    id      = number # ID de la VM en Proxmox
    ip      = string # IP fija
    cores   = number # Núcleos de CPU
    memoria = number # RAM en MB
    disco   = number # Tamaño del disco en GB
    rol     = string # Etiqueta en Proxmox: "k3s" o "atacante"
  }))
  default = {
    "k3s-master"  = { id = 201, ip = "192.168.1.210", cores = 2, memoria = 4096, disco = 30, rol = "k3s" }
    "k3s-worker1" = { id = 202, ip = "192.168.1.202", cores = 2, memoria = 4096, disco = 30, rol = "k3s" }
    "k3s-worker2" = { id = 203, ip = "192.168.1.203", cores = 2, memoria = 4096, disco = 30, rol = "k3s" }
    # VM desde la que se lanzan las pruebas de ataque (fuera del clúster)
    "atacante"    = { id = 204, ip = "192.168.1.230", cores = 2, memoria = 2048, disco = 20, rol = "atacante" }
  }
}
