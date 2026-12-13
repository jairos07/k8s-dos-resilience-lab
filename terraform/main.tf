# Recurso que crea las VMs en Proxmox
# for_each: crea una VM por cada entrada del mapa "vms" (3 VMs con un solo bloque)
resource "proxmox_virtual_environment_vm" "k3s" {
  for_each = var.vms

  name      = each.key                   # Nombre: k3s-master, k3s-worker1...
  node_name = var.nodo_proxmox           # Nodo de Proxmox (pve)
  vm_id     = each.value.id              # ID: 201, 202, 203
  tags      = [each.value.rol, "terraform"]       # Etiquetas visibles en la web de Proxmox

  # Si hay que borrar la VM, apagarla a la fuerza en vez de esperar un apagado limpio
  stop_on_destroy = true

  # Clonar la plantilla cloud-init
  clone {
    vm_id = var.plantilla_id
    full  = true # Clon completo: disco independiente de la plantilla
  }

  # QEMU Guest Agent desactivado de momento: la imagen cloud no lo trae instalado
  # y Terraform se quedaría esperándolo. Lo instalaremos con Ansible.
  agent {
    enabled = true
  }

  # CPU: "host" pasa a la VM las instrucciones reales del procesador (mejor rendimiento)
  cpu {
    cores = each.value.cores
    type  = "host"
  }

  # Memoria RAM en MB
  memory {
    dedicated = each.value.memoria
  }

  # Disco principal: se amplía a 30 GB al clonar
  disk {
    datastore_id = var.datastore
    interface    = "scsi0"
    size         = each.value.disco
  }

  # Tarjeta de red conectada a la LAN (vmbr0)
  network_device {
    bridge = "vmbr0"
  }

  # Consola serie (necesaria para ver la consola de las imágenes cloud)
  serial_device {}
  vga {
    type = "serial0"
  }

  # Configuración cloud-init: se aplica en el primer arranque de cada VM
  initialization {
    datastore_id = var.datastore

    # IP fija y puerta de enlace
    ip_config {
      ipv4 {
        address = "${each.value.ip}/24"
        gateway = var.gateway
      }
    }

    # Servidor DNS
    dns {
      servers = [var.gateway]
    }

    # Usuario "ubuntu" con tu clave SSH pública (sin contraseña)
    user_account {
      username = "ubuntu"
      keys     = [trimspace(file(pathexpand(var.ssh_public_key_path)))]
    }
  }
}

# Al terminar, mostrar el nombre e IP de cada VM
output "ips_vms" {
  value = { for nombre, vm in var.vms : nombre => vm.ip }
}
