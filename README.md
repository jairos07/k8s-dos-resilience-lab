# k8s-dos-resilience-lab

![Proxmox](https://img.shields.io/badge/Proxmox-VE_9.2-E57000?logo=proxmox&logoColor=white)
![Terraform](https://img.shields.io/badge/Terraform-1.17-7B42BC?logo=terraform&logoColor=white)
![Ansible](https://img.shields.io/badge/Ansible-core_2.16-EE0000?logo=ansible&logoColor=white)
![k3s](https://img.shields.io/badge/k3s-v1.37-FFC61C?logo=k3s&logoColor=black)
![Ubuntu](https://img.shields.io/badge/Ubuntu-24.04_LTS-E95420?logo=ubuntu&logoColor=white)
![Tailscale](https://img.shields.io/badge/Tailscale-subnet_router-242424?logo=tailscale&logoColor=white)
![Estado](https://img.shields.io/badge/estado-en_desarrollo-yellow)

Laboratorio **Blue Team** en Kubernetes (k3s) sobre Proxmox: alta disponibilidad, balanceo de carga con MetalLB e Ingress, y **mitigación y detección de ataques DoS en capa 7** con rate limiting, autoescalado, CrowdSec, Wazuh y Grafana. Incluye pruebas de ataque con comparativa antes/después.

> **Alcance honesto:** un clúster en un homelab no puede frenar un DDoS volumétrico real (satura antes el enlace de Internet). Este proyecto se centra en lo que sí se puede defender desde la infraestructura propia: **ataques de capa 7 (aplicación)**, resiliencia ante caídas de nodos y detección temprana.

---

## Índice

1. [Topología](#topología)
2. [Inventario de máquinas](#inventario-de-máquinas)
3. [Stack tecnológico](#stack-tecnológico)
4. [Estructura del repositorio](#estructura-del-repositorio)
5. [Fase 1: Infraestructura como código](#fase-1-infraestructura-como-código)
6. [Incidencias resueltas](#incidencias-resueltas)
7. [Cómo reproducirlo](#cómo-reproducirlo)
8. [Hoja de ruta](#hoja-de-ruta)

---

## Topología

```
                          Internet
                             │
                     ┌───────┴───────┐
                     │    Router     │  192.168.1.1
                     └───────┬───────┘
                             │  LAN 192.168.1.0/24
   ┌─────────────────────────┴──────────────────────────────┐
   │  PVE1 · Proxmox VE 9.2 · 192.168.1.100                  │
   │  Xeon 10c/20t · 32 GB RAM                               │
   │                                                         │
   │   ┌──────────────┐  ┌──────────────┐  ┌──────────────┐  │
   │   │  k3s-master  │  │ k3s-worker1  │  │ k3s-worker2  │  │
   │   │ control-plane│  │    worker    │  │    worker    │  │
   │   │ 192.168.1.210│  │ 192.168.1.202│  │ 192.168.1.203│  │
   │   │   VM 201     │  │   VM 202     │  │   VM 203     │  │
   │   └──────────────┘  └──────────────┘  └──────────────┘  │
   │            ▲  clonadas desde plantilla 9000 (cloud-init) │
   └────────────┼────────────────────────────────────────────┘
                │
                │  Tailscale (PVE1 = subnet router 192.168.1.0/24)
                │
        ┌───────┴────────┐
        │ Portátil admin │  Terraform · Ansible · Git
        └────────────────┘
```

---

## Inventario de máquinas

| VM | ID | IP | Rol | vCPU | RAM | Disco |
|---|---|---|---|---|---|---|
| `ubuntu-2404-cloudinit` | 9000 | — | Plantilla cloud-init | 2 | 2 GB | 3,5 GB |
| `k3s-master` | 201 | 192.168.1.210 | Control plane | 2 | 4 GB | 30 GB |
| `k3s-worker1` | 202 | 192.168.1.202 | Worker | 2 | 4 GB | 30 GB |
| `k3s-worker2` | 203 | 192.168.1.203 | Worker | 2 | 4 GB | 30 GB |

Todas las VMs del clúster se crean con **Terraform** y se configuran con **Ansible**: ninguna se ha instalado a mano.

---

## Stack tecnológico

| Capa | Herramienta | Para qué |
|---|---|---|
| Virtualización | Proxmox VE 9.2 | Hipervisor que aloja las VMs |
| Aprovisionamiento | Terraform + provider `bpg/proxmox` v0.125.2 | Crear las VMs como código |
| Configuración | Ansible | Preparar los nodos e instalar k3s |
| Sistema base | Ubuntu 24.04 cloud image + cloud-init | IP, usuario y clave SSH en el primer arranque |
| Orquestación | k3s v1.37.3 | Kubernetes ligero (1 master + 2 workers) |
| Acceso remoto | Tailscale (subnet router) | Administrar la LAN del homelab desde fuera |
| Balanceo *(fase 2)* | MetalLB + Traefik | IP virtual y reparto de tráfico |
| Mitigación *(fase 4)* | Rate limiting, HPA, CrowdSec | Frenar ataques de capa 7 |
| Detección *(fase 5)* | Wazuh, Prometheus, Grafana | Logs, métricas y alertas |

---

## Estructura del repositorio

```
k8s-dos-resilience-lab/
├── terraform/            # Infraestructura como código (VMs en Proxmox)
│   ├── providers.tf      # Provider bpg/proxmox y conexión por token de API
│   ├── variables.tf      # Datos del homelab y definición de las VMs
│   ├── main.tf           # Recurso que clona la plantilla y aplica cloud-init
│   └── .terraform.lock.hcl
├── ansible/              # Configuración de los nodos
│   ├── ansible.cfg
│   ├── inventory.yml     # Grupos master y workers
│   └── playbooks/
│       ├── 01-base.yml   # Actualización, paquetes, zona horaria, reinicio
│       └── 02-k3s.yml    # Instalación del clúster k3s
├── docs/                 # Documentación ampliada
├── scenarios/            # Escenarios de ataque (fase 3)
├── detections/           # Reglas de detección (fase 5)
├── playbooks/            # Playbooks de respuesta a incidentes
├── evidence/             # Resultados y métricas de las pruebas
└── img/                  # Capturas de cada paso
```

> `terraform.tfvars` (token de la API) y los ficheros `*.tfstate` están excluidos en `.gitignore` y **nunca** se suben al repositorio.

---

## Fase 1: Infraestructura como código

### 1.1 Plantilla cloud-init en Proxmox

Se usa la **imagen cloud oficial de Ubuntu 24.04** en lugar de la ISO del instalador: viene ya instalada y preparada para cloud-init, lo que permite clonarla y que cada VM se configure sola en el primer arranque (IP, usuario, clave SSH y hostname únicos).

Pasos: descarga de la imagen, creación de la VM 9000 sin disco, importación de la imagen como `scsi0`, unidad CloudInit, consola serie, orden de arranque y conversión a plantilla.

<!-- Ajusta los nombres si tus capturas se llaman distinto -->
![Plantilla - hardware](img/proxmox/proxmox-hardware-completa.png)

### 1.2 Usuario y token de API para Terraform (mínimo privilegio)

Terraform **no usa root**: tiene su propio usuario `terraform@pve` con un token de API y solo los roles que necesita:

| Rol | Motivo |
|---|---|
| `PVEVMAdmin` | Crear, clonar y gestionar VMs |
| `PVEDatastoreUser` | Reservar espacio para los discos |
| `PVESDNUser` | Conectar las VMs al puente `vmbr0` |
| `PVEAuditor` | Leer el estado del nodo |

![Permisos](img/proxmox/proxmox-permisos-comprobacion.png)

### 1.3 Despliegue de las VMs con Terraform

Un único recurso con `for_each` crea las 3 VMs a partir de un mapa de variables. Añadir o quitar un nodo es editar una línea.

```bash
terraform init      # descarga el provider bpg/proxmox
terraform plan      # simula: 3 to add
terraform apply     # crea las VMs (~45 s)
```

![terraform apply](img/terraform/03-terraform-creando-vms.png)

### 1.4 Acceso remoto con Tailscale

El homelab se administra en remoto. PVE1 actúa como **subnet router** de Tailscale y anuncia `192.168.1.0/24`, de modo que el portátil de administración llega a las VMs sin abrir ningún puerto a Internet.

### 1.5 Preparación de los nodos con Ansible

- `01-base.yml`: actualiza el sistema, instala `qemu-guest-agent`, `curl` y `htop`, fija la zona horaria (necesaria para correlacionar logs con el SIEM) y reinicia solo si hace falta.
- Es **idempotente**: una segunda ejecución no cambia nada.

![Idempotencia](img/ansible/03-idempotencia.png)

### 1.6 Clúster k3s con Ansible

- `02-k3s.yml` instala k3s en el master con `--disable servicelb` (se usará MetalLB), lee el token del clúster y une los workers.
- El token se gestiona con `no_log: true` para que no aparezca en la salida.

```
NAME          STATUS   ROLES           VERSION        INTERNAL-IP
k3s-master    Ready    control-plane   v1.37.3+k3s1   192.168.1.210
k3s-worker1   Ready    <none>          v1.37.3+k3s1   192.168.1.202
k3s-worker2   Ready    <none>          v1.37.3+k3s1   192.168.1.203
```

![Nodos k3s](img/k3s/01-nodos.png)

---

## Incidencias resueltas

### Conflicto de IP en el master

**Síntoma:** desde el portátil (vía Tailscale) respondían `.202` y `.203`, pero no `.201`. Desde PVE1 sí respondía.

**Diagnóstico** con `tcpdump -ni any icmp` en PVE1: los paquetes entraban por `tailscale0` y PVE1 los reenviaba, pero salían por la tarjeta física `enp6s0` en lugar de hacia la interfaz virtual de la VM. La tabla ARP apuntaba `.201` a **otro dispositivo de la LAN** con la misma IP.

**Solución:** cambiar una línea en `variables.tf` (`.201` → `.210`) y recrear solo esa VM:

```bash
terraform apply -replace='proxmox_virtual_environment_vm.k3s["k3s-master"]'
```

**Lección:** comprobar IPs con `ping` no basta. La señal fiable es *"Destination Host Unreachable"* (nadie responde a ARP). Las IPs estáticas deben quedar fuera del rango DHCP del router.

---

## Cómo reproducirlo

**Requisitos:** Proxmox VE con una plantilla cloud-init, Terraform ≥ 1.6, Ansible y una clave SSH ed25519.

```bash
# 1. Credenciales (no se suben al repo)
cd terraform
cat > terraform.tfvars << 'EOF'
proxmox_endpoint  = "https://IP_DE_PROXMOX:8006/"
proxmox_api_token = "terraform@pve!tf-token=SECRETO"
EOF

# 2. Crear las VMs
terraform init && terraform apply

# 3. Configurar nodos e instalar k3s
cd ../ansible
ansible all -m ping
ansible-playbook playbooks/01-base.yml
ansible-playbook playbooks/02-k3s.yml
```

---

## Hoja de ruta

- [x] **Fase 1 · Infraestructura:** plantilla cloud-init, VMs con Terraform, nodos y k3s con Ansible
- [ ] **Fase 2 · Balanceo:** kubectl, MetalLB, app de prueba con réplicas detrás de Traefik
- [ ] **Fase 3 · Ataque base:** VM atacante, métricas (Prometheus/Grafana) y ataques sin protección
- [ ] **Fase 4 · Mitigación:** rate limiting en Traefik, autoescalado (HPA) y CrowdSec
- [ ] **Fase 5 · Detección:** logs del ingress a Wazuh y alertas en Grafana
- [ ] **Fase 6 · Validación:** repetir los ataques y comparar antes/después
- [ ] **Fase 7 · Conclusiones:** resultados, limitaciones y mejoras

---

> ⚠️ Todas las pruebas de ataque se realizan **exclusivamente contra infraestructura propia** en un entorno de laboratorio aislado.

**Autor:** [jairos07](https://github.com/jairos07) · Proyecto de portfolio Blue Team
