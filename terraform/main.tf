# Prueba: pedir a Proxmox la lista de nodos (solo lectura)
data "proxmox_virtual_environment_nodes" "nodos" {}

# Mostrar por pantalla los nombres de los nodos encontrados
output "nodos_proxmox" {
  value = data.proxmox_virtual_environment_nodes.nodos.names
}
