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
6. [Fase 2: Balanceo y alta disponibilidad](#fase-2-balanceo-y-alta-disponibilidad)
7. [Fase 3: Ataque base (en curso)](#fase-3-ataque-base-en-curso)
8. [Incidencias resueltas](#incidencias-resueltas)
9. [Cómo reproducirlo](#cómo-reproducirlo)
10. [Hoja de ruta](#hoja-de-ruta)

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

> Además de las 3 VMs del clúster hay una **VM atacante** (`192.168.1.230`, VM 204) fuera del clúster, desde la que se lanzan las pruebas de carga.

**IPs virtuales (MetalLB, modo L2, pool `192.168.1.220-225`):**

| IP | Servicio |
|---|---|
| `192.168.1.220` | Traefik (Ingress, punto de entrada de la app) |
| `192.168.1.221` | Grafana |

---

## Inventario de máquinas

| VM | ID | IP | Rol | vCPU | RAM | Disco |
|---|---|---|---|---|---|---|
| `ubuntu-2404-cloudinit` | 9000 | — | Plantilla cloud-init | 2 | 2 GB | 3,5 GB |
| `k3s-master` | 201 | 192.168.1.210 | Control plane | 2 | 4 GB | 30 GB |
| `k3s-worker1` | 202 | 192.168.1.202 | Worker | 2 | 4 GB | 30 GB |
| `k3s-worker2` | 203 | 192.168.1.203 | Worker | 2 | 4 GB | 30 GB |
| `atacante` | 204 | 192.168.1.230 | Generador de ataques (k6, slowhttptest, hping3) | 2 | 2 GB | 20 GB |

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
| Balanceo | MetalLB v0.16.1 (L2) + Traefik | IP virtual y reparto de tráfico |
| Métricas | kube-prometheus-stack (Helm) + dashboard Grafana 17346 | Observar CPU de pods y tráfico del Ingress |
| Ataque | k6, slowhttptest, hping3 | Generar HTTP flood, Slowloris y SYN flood |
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
│       ├── 01-base.yml       # Actualización, paquetes, zona horaria, reinicio
│       ├── 02-k3s.yml        # Instalación del clúster k3s
│       ├── 03-kubeconfig.yml # Obtener el kubeconfig (se guarda fuera del repo)
│       └── 04-atacante.yml   # Herramientas de ataque en la VM atacante
├── k8s/                  # Manifiestos de Kubernetes
│   ├── metallb/pool.yaml # Pool de IPs 192.168.1.220-225 en modo L2
│   ├── app/whoami.yaml   # App de prueba (3 réplicas, Service, Ingress)
│   └── monitoring/       # values.yaml de Helm y PodMonitor de Traefik
├── docs/                 # Documentación ampliada
├── scenarios/            # Escenarios de ataque (k6): 01-http-flood.js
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

Un único recurso con `for_each` crea las VMs a partir de un mapa de variables (los 3 nodos del clúster y, más adelante, la VM atacante). Añadir o quitar una máquina es editar una línea. El campo `rol` (`k3s` / `atacante`) se usa como etiqueta en Proxmox.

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

- `03-kubeconfig.yml` descarga el kubeconfig del master y lo guarda **fuera del repositorio** (es una credencial de administrador del clúster), de modo que `kubectl` funciona desde el portátil.

![kubectl desde el portátil](img/k3s/02-kubectl-local.png)

---

## Fase 2: Balanceo y alta disponibilidad

### 2.1 MetalLB: IP virtual para el clúster

k3s se instaló con `--disable servicelb`, así que quien asigna IPs a los servicios `LoadBalancer` es **MetalLB v0.16.1** en modo L2. El pool es `192.168.1.220-225`; antes de usarlo se comprobó con ARP que esas IPs estaban libres (lección del conflicto de IP de la fase 1).

Traefik, el Ingress controller que trae k3s, recibe la `192.168.1.220`. La respuesta `404 page not found` es correcta: Traefik responde, pero todavía no hay ninguna regla de Ingress.

![MetalLB y Traefik](img/k3s/03-metallb-traefik.png)

### 2.2 App de prueba con 3 réplicas

`traefik/whoami` responde con el nombre del pod que atiende cada petición, lo que permite **ver** el reparto de carga. El manifiesto (`k8s/app/whoami.yaml`) incluye:

- **3 réplicas** repartidas entre nodos con `topologySpreadConstraints` (una por nodo, incluido el master).
- **`requests`/`limits` de CPU** (50m / 200m): sin ellos no se podría autoescalar en la fase 4 y un ataque podría dejar sin recursos al nodo entero.
- Service + Ingress (`/` → `whoami`).

Seis peticiones seguidas a `192.168.1.220` llegan a los tres pods:

![Balanceo entre réplicas](img/k3s/04-balanceo.png)

### 2.3 Prueba de failover

Se apaga de golpe `k3s-worker1` (`poweroff -f` lanzado con Ansible) mientras un bucle de `curl` pide la página cada pocos milisegundos (a la izquierda; a la derecha, el comando).

![Failover](img/k3s/05-failover.png)

**Resultado:** el servicio siguió respondiendo con los pods de los otros dos nodos. Durante los segundos que Kubernetes tarda en detectar el nodo caído aparecen **unas pocas peticiones fallidas (`FALLO`)**: Traefik sigue enviando tráfico al pod del nodo apagado hasta que se retira de los endpoints. Es el comportamiento esperado y queda como tiempo de recuperación a medir en la fase 6.

---

## Fase 3: Ataque base (en curso)

Objetivo: medir cómo se comporta la app **sin ninguna protección**, para poder comparar después (fase 6).

### 3.1 VM atacante

Se crea con Terraform (VM 204, `192.168.1.230`, rol `atacante`) fuera del clúster, para que el ataque llegue por la red como lo haría uno real. El playbook `04-atacante.yml` instala **k6** (HTTP flood), **slowhttptest** (Slowloris) y **hping3** (SYN flood).

### 3.2 Monitorización: Prometheus y Grafana

`kube-prometheus-stack` instalado con Helm (`k8s/monitoring/values.yaml`):

- Grafana expuesto en `192.168.1.221` con una IP fija de MetalLB. La contraseña de admin vive en un **Secret de Kubernetes** (`grafana-admin`), nunca en el repo.
- Retención de 7 días de métricas.
- Se desactivan los componentes que k3s no expone (scheduler, controller-manager, etcd, kube-proxy) para evitar alertas falsas.
- Un **PodMonitor** (`k8s/monitoring/traefik-podmonitor.yaml`) hace que Prometheus recoja las métricas de Traefik, visualizadas con el dashboard comunitario **17346**.

![Dashboard de Traefik en Grafana](img/monitoring/02-grafana-traefik.png)

### 3.3 Ataque 1: HTTP flood sin protección

Script: [`scenarios/01-http-flood.js`](scenarios/01-http-flood.js). Hasta 200 usuarios virtuales (VUs) piden `http://192.168.1.220/` en bucle y sin pausas durante 3 minutos (subida a 50 VUs, escalada a 200, pico de 1 minuto, bajada). Salida completa en [`evidence/01-http-flood-sin-proteccion.txt`](evidence/01-http-flood-sin-proteccion.txt).

![k6 en ejecución](img/ataques/01-ataque.png)

**Resultados:**

| Métrica | Valor |
|---|---|
| Peticiones totales | 356.832 |
| Caudal medio | 1.982 req/s (pico de ~2,09K req/s según Traefik) |
| Errores (`http_req_failed`) | 0 % |
| Latencia media / mediana | 65 ms / 32 ms |
| Latencia p90 / p95 | 176 ms / 260 ms |
| Latencia máxima | 1,53 s |

**Lo que se observa en los pods:** los 3 pods de `whoami` suben a ~200m de CPU, **el límite configurado** (`kubectl top`), es decir, quedan saturados. Grafana lo confirma: la utilización de CPU respecto a las *requests* llega al 247 %.

![kubectl top pods durante el ataque](img/ataques/02-ataque.png)
![Grafana: CPU de los pods](img/ataques/03-ataque.png)
![Grafana: tráfico en Traefik](img/ataques/04-ataque.png)

**Lectura honesta del resultado:** esta app es muy ligera, así que 2.000 req/s **no la tumban**: no hay errores y todas las respuestas son 200. Lo que sí se degrada es la latencia (la cola del p95/máx. crece al llegar los pods a su límite de CPU) y el Apdex de Traefik baja de 1 a ~0,97. En el dashboard aparecen también peticiones `499` (cliente que cierra la conexión), pero **no son del ataque**: vienen de la prueba de failover, cuyo bucle usaba `curl -m 2`; al apagar `worker1` esas peticiones se cortaron a los 2 s (de ahí su latencia de 1,91 s). Ya aparecían en el dashboard antes del flood, y k6 terminó con 0 iteraciones interrumpidas. Este resultado es la **línea base**: los pods sin protección se saturan, pero el servicio aguanta. Las siguientes pruebas (Slowloris, y repetir el flood con rate limiting y HPA) son las que permitirán comparar.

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

### Deriva detectada por Terraform

**Síntoma:** en la portada de Grafana aparecía `1 node not ready` y pods pendientes.

![Grafana con un nodo no listo](img/monitoring/01-grafana-demo.png)

**Causa:** `k3s-worker1` se quedó apagado tras la prueba de failover. Al hacer `terraform apply` para crear la VM atacante, Terraform detectó la **deriva** entre el estado deseado y el real (`started = false` → `true`) y volvió a encender el nodo.

**Lección:** el código es la fuente de verdad. Terraform no solo crea la infraestructura: también revierte los cambios manuales (aquí, un apagado forzado deliberado) la siguiente vez que se aplica.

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
ansible-playbook playbooks/03-kubeconfig.yml

# 4. Balanceo y app de prueba (kubectl desde el portátil)
# (MetalLB se instala antes con su manifiesto oficial v0.16.1)
kubectl apply -f k8s/metallb/pool.yaml
kubectl apply -f k8s/app/whoami.yaml

# 5. Monitorización (la contraseña se pide por teclado y no queda en el historial)
kubectl create namespace monitoring
read -s -p "Contraseña para Grafana: " GPASS; echo
kubectl create secret generic grafana-admin -n monitoring \
  --from-literal=admin-user=admin --from-literal=admin-password="$GPASS"
unset GPASS
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm install monitoring prometheus-community/kube-prometheus-stack \
  -n monitoring -f k8s/monitoring/values.yaml
kubectl apply -f k8s/monitoring/traefik-podmonitor.yaml

# 6. Ataque (desde la VM atacante)
ansible-playbook playbooks/04-atacante.yml
k6 run scenarios/01-http-flood.js
```

---

## Hoja de ruta

- [x] **Fase 1 · Infraestructura:** plantilla cloud-init, VMs con Terraform, nodos y k3s con Ansible
- [x] **Fase 2 · Balanceo:** kubectl, MetalLB, app de prueba con réplicas detrás de Traefik, prueba de failover
- [ ] **Fase 3 · Ataque base:** VM atacante ✅, métricas (Prometheus/Grafana) ✅, HTTP flood ✅ · pendiente: Slowloris y SYN flood
- [ ] **Fase 4 · Mitigación:** rate limiting en Traefik, autoescalado (HPA) y CrowdSec
- [ ] **Fase 5 · Detección:** logs del ingress a Wazuh y alertas en Grafana
- [ ] **Fase 6 · Validación:** repetir los ataques y comparar antes/después
- [ ] **Fase 7 · Conclusiones:** resultados, limitaciones y mejoras

---

> ⚠️ Todas las pruebas de ataque se realizan **exclusivamente contra infraestructura propia** en un entorno de laboratorio aislado.

**Autor:** [jairos07](https://github.com/jairos07) · Proyecto de portfolio Blue Team
