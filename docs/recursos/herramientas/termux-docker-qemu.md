# Docker y Virtualización en Termux con `termux-docker-qemu` 🐳💻

El proyecto **`termux-docker-qemu`** (v0.10.0) es una solución avanzada desarrollada por **Ivam3** para poder ejecutar el demonio de Docker de manera estable dentro de un entorno emulado en Termux. Esto sortea la limitación del kernel de Android (el cual carece de soporte nativo para `cgroups` y namespaces necesarios para correr Docker de manera nativa).

Desde la **v0.10.0** el tamaño de la VM se calcula en cada arranque a partir del hardware real del dispositivo (RAM y núcleos), sin valores fijos, y las actualizaciones del paquete ya no tocan el disco de la VM.

---

## ⚠️ Clarificación Importante: `termux-docker-qemu` vs `qemufy`

Es fundamental no confundir estas dos herramientas de virtualización de la suite, ya que persiguen objetivos totalmente distintos:

* **`termux-docker-qemu`**: Diseñado exclusivamente para levantar una máquina virtual ligera de Alpine Linux con soporte nativo de red y almacenamiento para correr y administrar contenedores **Docker** en Termux de forma optimizada.
* **`qemufy`**: Creado específicamente con el fin de convertir imágenes de máquinas virtuales de plataformas de retos de ciberseguridad (como **TheHackersLabs** o similares) que se distribuyen originalmente en formatos para VMware (`.vmdk`) o VirtualBox (`.ova`), convirtiéndolas al formato `.qcow2` compatible con QEMU para poder resolver los retos CTF a nivel local (LAN) desde Termux.

---

## 🚀 1. Sintaxis de Ejecución

Para iniciar la máquina virtual con el entorno Docker, ejecuta el comando de la suite indicando el sistema operativo de la máquina virtual (por defecto, `alpine`) y, opcionalmente, si deseas salida gráfica (`x11`):

```bash
termux-docker-qemu <nombre_sistema_operativo> [x11]
```

### Ejemplos de uso:
* **Ejecución estándar (Terminal no gráfica - recomendado)**:
  ```bash
  termux-docker-qemu alpine
  ```
  *(Inicia la VM en modo `-nographic` empleando la salida serial de la terminal, lo que reduce el consumo de memoria RAM y CPU).*
* **Ejecución gráfica SDL / VirGL 3D (Aceleración GPU)**:
  ```bash
  termux-docker-qemu alpine x11 sdl
  ```
  *(Utiliza `-device virtio-vga-gl` y `-display sdl,gl=on` enviando la aceleración 3D del host a la VM. Requiere instalar `mesa-dri-gallium mesa-egl mesa-gl` en Alpine).*
* **Ejecución gráfica TCP Bridge (Ultra Ligero)**:
  ```bash
  termux-docker-qemu alpine x11 tcp
  ```
  *(Puentea el socket UNIX de Termux:X11 vía `socat` en el puerto TCP 6000. QEMU corre en modo `-nographic` reduciendo el uso de CPU. En Alpine ejecuta `source /termux2alpine/x11_env.sh` y abre apps como `xfce4-terminal &` o la sesión con `xfce4-session &`).*
* **Ejecución gráfica VNC**:
  ```bash
  termux-docker-qemu alpine x11 vnc
  ```
  *(Inicia servidor VNC en el puerto `5900` para conectarte desde clientes VNC externos).*
* **Acceso SSH sin consola gráfica**:
  ```bash
  termux-docker-qemu alpine ssh
  termux-docker-qemu alpine ssh 'docker ps'
  ```
  *(Abre una sesión SSH o ejecuta un comando puntual dentro de la VM).*
* **Preparar la llave SSH**:
  ```bash
  termux-docker-qemu ssh-setup
  ```
  *(Crea la llave ed25519 del dispositivo si no existe y muestra la línea que hay que autorizar dentro del guest).*
* **Instantáneas del disco (QCOW2)**:
  ```bash
  termux-docker-qemu alpine snapshot antes-de-actualizar
  termux-docker-qemu alpine snapshots
  termux-docker-qemu alpine restore antes-de-actualizar
  termux-docker-qemu alpine snapshot-delete antes-de-actualizar
  ```
  *(Checkpoints copy-on-write: solo guardan los bloques modificados. La VM debe estar detenida).*

---

## 📶 2. Mapeo de Puertos por Defecto

Cuando la máquina virtual de Alpine inicia, QEMU establece un túnel de red de reenvío de puertos (`hostfwd`) hacia la IP de `localhost` en Termux. Esto permite interactuar con los servicios de la VM directamente desde tu terminal local de Termux o el navegador de tu celular:

| Puerto local en Termux | Puerto dentro de la VM (Alpine) | Servicio Asignado |
| :--- | :--- | :--- |
| **`2222`** | `22` | **SSH** (Acceso seguro a la terminal de la VM) |
| **`8080`** | `80` | **HTTP** (Servidor web local / Nginx / Apache de tus contenedores) |
| **`2121`** | `21` | **FTP** (Transferencia rápida de archivos) |
| **`8000`** | `8000` | Puerto de desarrollo general ( APIs o microservicios) |
| **`1080`** | `1080` | **SOCKS Proxy** / Túneles de red |
| **`5900`** | `5900` | **VNC** (Salida de pantalla de la VM, activo solo en modo `x11`) |

*Nota: los reenvíos escuchan solo en `127.0.0.1` por defecto. Con `QEMU_BIND=0.0.0.0` pasan a escuchar en toda la red local (útil para conectarse desde una PC, pero expone también HTTP, FTP, SOCKS y VNC). Cada puerto del host se puede cambiar con `QEMU_SSH_PORT`, `QEMU_HTTP_PORT`, `QEMU_FTP_PORT`, `QEMU_APP_PORT`, `QEMU_VNC_PORT` y `QEMU_SOCKS_PORT`.*

*Nota: la red interna es SLIRP/NAT con subred fija `10.0.2.0/24` (la guest recibe `10.0.2.15` y ve al host como `10.0.2.2`). Esa IP no es accesible desde fuera: desde Termux siempre se usa `127.0.0.1:<puerto>`.*

---

## 📁 3. El Volumen Compartido: `termux2alpine`

Para facilitar la transferencia de scripts, exploits, diccionarios de contraseñas u otros archivos entre Termux y la máquina virtual emulada, `termux-docker-qemu` monta un puente directo de almacenamiento mediante el controlador VirtFS de QEMU.

### Características:
* **Ruta en Termux**: El directorio local compartido se encuentra ubicado en:
  `~/.local/share/termux-docker-qemu/alpine/termux2alpine`
* **Tag de Montaje**: El directorio se monta en la VM utilizando el tag de seguridad **`termux2alpine`** (o `termux2<sistema_operativo>`).
* **Cómo usarlo**: Todo archivo que deposites en la ruta anterior dentro de Termux se verá reflejado instantáneamente dentro de la máquina virtual de Alpine en su respectivo directorio de montaje local, simplificando el flujo de trabajo sin requerir servidores de red externos.

---

## 🔐 4. Acceso SSH

La llave es **por dispositivo**: no viene incluida en el paquete ni se comparte entre usuarios. `ssh-setup` la crea en el primer uso (ed25519 sin passphrase en `~/.ssh/id_alpine_qemu`, configurable con `QEMU_SSH_KEY`) y solo imprime la mitad pública:

```sh
apk add openssh
mkdir -p /root/.ssh && chmod 700 /root/.ssh
echo 'ssh-ed25519 AAAA... termux-docker-qemu' >> /root/.ssh/authorized_keys
chmod 600 /root/.ssh/authorized_keys
rc-update add sshd && rc-service sshd restart
```

Luego, desde Termux: `termux-docker-qemu alpine ssh` (equivale a `ssh -i ~/.ssh/id_alpine_qemu -p 2222 root@127.0.0.1`). El usuario se cambia con `QEMU_SSH_USER`.

---

## ⚙️ 5. Rendimiento y actualizaciones

* **CPU**: `min(nproc, 4)` vCPUs con `qemu64,+ssse3,+sse4.1,+sse4.2,+popcnt`. AVX/AVX2 va deshabilitado a propósito porque su emulación en TCG provoca `Illegal instruction` (Bun/opencode, partes de Firefox). Si algo lo necesita: `QEMU_CPU=max`.
* **RAM**: mitad de `MemTotal + SwapTotal`, limitada a 1–12 GiB, recalculada en cada arranque. Override: `QEMU_RAM` (MiB).
* **Disco**: QCOW2 con `virtio-blk-pci`, `discard=on` y `cache=writeback` (con `QEMU_CACHE=unsafe` es más rápido pero puede corromperse si Android mata QEMU).
* **Actualizar sin perder datos**: desde 0.10.0 el `prerm` no borra nada y el `postinst` detecta un `*.qcow2` existente y sale con *"Existing data was not modified"*. Para volver a ver los menús: `TERMUX_DOCKER_QEMU_REINSTALL=1 pkg reinstall termux-docker-qemu`. Para empezar de cero, borra el disco a mano.
* **Desde 0.9.5 o anterior**: ese `prerm` sí borraba la VM al actualizar; neutralízalo antes del `pkg upgrade` con `: > "$PREFIX/var/lib/dpkg/info/termux-docker-qemu.prerm"`.
