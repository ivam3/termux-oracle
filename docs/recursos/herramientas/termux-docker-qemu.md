# Docker y Virtualización en Termux con `termux-docker-qemu` 🐳💻

El proyecto **`termux-docker-qemu`** (v1.0.0) es una solución avanzada desarrollada por **Ivam3** para ejecutar máquinas virtuales Linux **x86_64** con QEMU desde Termux. Sortea la limitación del kernel de Android (sin `cgroups` ni namespaces para contenedores) arrancando un Linux completo donde **Docker corre dentro del invitado**, con red VirtIO, disco QCOW2, carpeta compartida 9p y escritorio opcional.

Desde la **v1.0.0** el paquete es multi-SO: gestiona cuatro perfiles (Alpine, Ubuntu, Kali y Debian) con la misma CLI, aprovisiona las imágenes cloud con **cloud-init** sin preguntas y deja el escritorio como algo que se añade después, sin reinstalar la VM.

---

## ⚠️ Clarificación Importante: `termux-docker-qemu` vs `qemufy`

Es fundamental no confundir estas dos herramientas de virtualización de la suite, ya que persiguen objetivos totalmente distintos:

* **`termux-docker-qemu`**: Diseñado para levantar máquinas virtuales Linux ligeras (Alpine, Ubuntu, Kali, Debian) con soporte nativo de red y almacenamiento para correr y administrar contenedores **Docker** en Termux de forma optimizada.
* **`qemufy`**: Creado específicamente con el fin de convertir imágenes de máquinas virtuales de plataformas de retos de ciberseguridad (como **TheHackersLabs** o similares) que se distribuyen originalmente en formatos para VMware (`.vmdk`) o VirtualBox (`.ova`), convirtiéndolas al formato `.qcow2` compatible con QEMU para poder resolver los retos CTF a nivel local (LAN) desde Termux.

---

## 🧭 1. Perfiles Disponibles

| Perfil | Sistema | Imagen | Firmware | Usuario | Offset | Instalación |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| `alpine` | Alpine Linux 3.23.4 | ISO `alpine-virt` | UEFI | `root` | `0` | interactiva (`setup-alpine`) |
| `ubuntu` | Ubuntu 24.04 LTS | minimal cloud (noble) | UEFI | `ubuntu` | `1` | cloud-init |
| `kali` | Kali Linux 2026.3 | genericcloud (`.tar.xz` → qcow2) | BIOS | `kali` | `2` | cloud-init |
| `debian` | Debian 13 (trixie) | genericcloud | BIOS | `debian` | `3` | cloud-init |

Cada perfil tiene su propio disco, credenciales, puertos e instantáneas: borrar uno no afecta a los demás.

---

## 📦 2. Instalación

```bash
# Con i-HakLab:
apt install termux-docker-qemu

# O directamente desde Termux:
pkg install termux-docker-qemu

termux-docker-qemu --version   # 1.0.0
termux-docker-qemu list
```

El `postinst` **no descarga ninguna imagen**: solo deja el launcher y sus recursos en `$PREFIX/share/termux-docker-qemu` (`guest-init.sh`, `x11-setup.sh`, `ashrc.sh`, `answerfile.alpine` y el README) e instala el script `fixer` para reparaciones. Cada VM se crea de forma explícita con `install`, así que `pkg upgrade` nunca borra ni reinicia un invitado existente.

Las dependencias son `openssh`, `wget`, `curl`, `ca-certificates`, `procps`, `coreutils`, `qemu-utils`, `qemu-common`, `qemu-system-x86-64`, `busybox`, `tar` y `xz-utils`. El modo gráfico del lado del host vive en un paquete aparte (ver `termux-docker-qemu-x11.md`):

```bash
pkg install termux-docker-qemu-x11
```

---

## 🚀 3. Sintaxis de Ejecución

```bash
termux-docker-qemu list
termux-docker-qemu install <os> [--size GiB] [--force] [--no-verify]
termux-docker-qemu remove <os> [--force]
termux-docker-qemu <os>                          # consola serie
termux-docker-qemu <os> ssh [comando...]         # sesión o comando puntual
termux-docker-qemu <os> x11 [vnc|sdl|tcp]        # salida gráfica
termux-docker-qemu <os> x11-setup                # instala XFCE dentro del invitado
termux-docker-qemu <os> snapshot [nombre]
termux-docker-qemu <os> snapshots
termux-docker-qemu <os> restore <nombre>
termux-docker-qemu <os> snapshot-delete <nombre>
termux-docker-qemu ssh-setup [os]
```

### Crear una VM (una sola vez por sistema)

```bash
termux-docker-qemu install ubuntu          # 30 GiB por defecto
termux-docker-qemu install kali --size 40
termux-docker-qemu install debian
```

`install` crea el `.qcow2` (30 GiB por defecto, mínimo 8; si la imagen del fabricante es mayor se respeta su tamaño) y provisiona el sistema. En los perfiles cloud (Ubuntu, Kali y Debian) el disco parte de la imagen oficial y se configura solo con **cloud-init**: usuario, contraseña aleatoria, clave SSH, `sudo` sin contraseña, red y Docker. El primer arranque tarda **entre 10 y 25 minutos** porque instala Docker dentro del invitado.

`install` **no deja la VM en marcha**: la enciende para aprovisionar y la apaga al terminar. Si el disco ya existe y no se pasa `--force`, solo avisa y termina con código 0. `--force` borra disco, marcador `.provisioned` y `known_hosts`, pero reutiliza la imagen cacheada (`--no-verify` omite la comprobación de checksum de esa descarga).

### Arrancar y entrar

```bash
termux-docker-qemu ubuntu          # consola serie (login con usuario y contraseña)
termux-docker-qemu ubuntu ssh      # sesión SSH por clave, sin contraseña
termux-docker-qemu ubuntu ssh 'docker ps'
```

La consola serie es la vía recomendada para el primer arranque y para el instalador interactivo de Alpine; SSH necesita que el invitado haya terminado de arrancar (en cloud, tras el primer `cloud-init`).

### Administración

```bash
termux-docker-qemu list             # estado de los cuatro perfiles
termux-docker-qemu remove debian    # borra disco, seed e instantáneas (pide confirmación)
termux-docker-qemu ssh-setup ubuntu # muestra la clave y las credenciales
```

`list` muestra `not installed`, `ready` o `incomplete` (cloud con disco pero sin `.provisioned`), el tamaño real del disco y el puerto SSH de cada perfil.

---

## 📶 4. Mapeo de Puertos por Defecto

QEMU reenvía puertos del host a la IP `localhost` de Termux, así que se puede interactuar con los servicios del invitado desde la terminal o el navegador del teléfono:

| Servicio | Alpine | Ubuntu | Kali | Debian | Destino |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **SSH** | `2222` | `2223` | `2224` | `2225` | `22` |
| **HTTP** | `8080` | `8081` | `8082` | `8083` | `80` |
| **FTP** | `2121` | `2122` | `2123` | `2124` | `21` |
| **App / dev** | `8000` | `8001` | `8002` | `8003` | `8000` |
| **SOCKS** | `1080` | `1081` | `1082` | `1083` | `1080` |
| **VNC** | `5900` | `5901` | `5902` | `5903` | `5900` |

*Nota: los reenvíos escuchan solo en `127.0.0.1` por defecto. Con `QEMU_BIND=0.0.0.0` pasan a escuchar en toda la red local (útil para conectarse desde una PC, pero expone también HTTP, FTP, SOCKS y VNC). Cada puerto del host se puede cambiar con `QEMU_SSH_PORT`, `QEMU_HTTP_PORT`, `QEMU_FTP_PORT`, `QEMU_APP_PORT`, `QEMU_VNC_PORT` y `QEMU_SOCKS_PORT`.*

*Nota: la red interna es SLIRP/NAT con subred fija `10.0.2.0/24` (la guest recibe `10.0.2.15` y ve al host como `10.0.2.2`). Esa IP no es accesible desde fuera: desde Termux siempre se usa `127.0.0.1:<puerto>`.*

---

## 📁 5. El Volumen Compartido: `termux2<os>`

Para facilitar la transferencia de scripts, exploits, diccionarios de contraseñas u otros archivos entre Termux y la máquina virtual, `termux-docker-qemu` monta un puente directo de almacenamiento mediante el controlador VirtFS de QEMU.

### Características:

* **Ruta en Termux**: `~/.local/share/termux-docker-qemu/<os>/termux2<os>` (por ejemplo `.../ubuntu/termux2ubuntu`).
* **Tag de montaje**: `termux2<os>`; dentro del invitado aparece como `/termux2<os>` (por ejemplo `/termux2ubuntu`).
* **Cómo se usa**: todo archivo que deposites en la ruta anterior se ve reflejado al instante dentro de la VM, sin servidores de red externos.
* **Montaje**: `-virtfs local,path=<dir>,mount_tag=termux2<os>,security_model=none,fmode=0666,dmode=0777,multidevs=remap`. `security_model=passthrough` falla en Android (el `chown` por fichero devuelve `EPERM` al escribir) y el umask `0077` de Termux deja el export en `0700`, por eso el launcher fuerza `chmod 777` al directorio.
* **Tamaño de consola**: el launcher escribe `screen.txt` en esa carpeta en cada arranque con terminal (si hay TTY) y el invitado aplica `stty rows/columns` al iniciar sesión.

> **Kali y Debian no tienen carpeta compartida:** sus kernels cloud no incluyen los módulos 9p, así que `/termux2kali` y `/termux2debian` no se montan y tampoco se aplica el `stty`. Para pasar archivos usa `scp -P 2224` (Kali) o `scp -P 2225` (Debian), o instala `linux-image-amd64` dentro del invitado.

---

## 🔐 6. Acceso SSH y Credenciales

La llave es **por dispositivo**: no viene incluida en el paquete ni se comparte entre usuarios. El launcher la crea en el primer uso (ed25519 sin passphrase en `~/.ssh/id_termux_qemu`, configurable con `QEMU_SSH_KEY`) y nunca imprime la clave privada (solo la pública y, en cloud, las credenciales).

Las credenciales de cada invitado cloud se guardan en `~/.local/share/termux-docker-qemu/<os>/credentials.txt` (modo `600`) y se imprimen al final del `install`:

```
User: ubuntu
Password: 1c6847dd3cdf0b3856ac3cc4a17e0100
SSH key: ~/.ssh/id_termux_qemu
SSH command: termux-docker-qemu ubuntu ssh
```

La contraseña cloud es aleatoria (32 hex) y se **reutiliza** si se reinstala el perfil. En Alpine el usuario es `root` y la contraseña se elige durante el instalador interactivo (`setup-alpine`); para habilitar SSH por clave allí:

```sh
termux-docker-qemu alpine ssh-setup
# dentro de la VM:
apk add openssh
mkdir -p /root/.ssh && chmod 700 /root/.ssh
echo 'ssh-ed25519 AAAA... termux-docker-qemu' >> /root/.ssh/authorized_keys
chmod 600 /root/.ssh/authorized_keys
rc-update add sshd && rc-service sshd restart
```

Luego, desde Termux: `termux-docker-qemu alpine ssh` (equivale a `ssh -i ~/.ssh/id_termux_qemu -p 2222 root@127.0.0.1`). El usuario se cambia con `QEMU_SSH_USER`.

---

## ⚙️ 7. Rendimiento y Variables de Entorno

| Variable | Efecto |
| :--- | :--- |
| `QEMU_RAM` | RAM del invitado en MiB (por defecto mitad de `MemTotal+SwapTotal`, tope 4096, mínimo del perfil) |
| `QEMU_SMP` | vCPUs (por defecto `min(nproc, 4)`) |
| `QEMU_CPU` | modelo de CPU (`qemu64` con SSSE3/SSE4.x y sin AVX por defecto) |
| `QEMU_CACHE` | `writeback` (por defecto), `unsafe` o `none` |
| `QEMU_FIRMWARE` | `uefi` o `bios`, si se quiere forzar el del perfil |
| `QEMU_BIND` | dirección de los reenvíos y de VNC (`127.0.0.1` por defecto) |
| `QEMU_NET` / `QEMU_DHCPSTART` | subred SLIRP y primer lease DHCP |
| `QEMU_SSH_KEY` | clave privada (por defecto `~/.ssh/id_termux_qemu`) |
| `QEMU_EXTRA_ARGS` | argumentos extra para `qemu-system-x86_64` |
| `QEMU_PRINT=1` | imprime el comando QEMU ensamblado y sale |

* **CPU**: `min(nproc, 4)` vCPUs con `qemu64,+ssse3,+sse4.1,+sse4.2,+popcnt`. AVX/AVX2 va deshabilitado a propósito porque su emulación en TCG provoca `Illegal instruction` (Bun/opencode, partes de Firefox). Si algo lo necesita: `QEMU_CPU=max`.
* **RAM**: mitad de `MemTotal + SwapTotal`, con el mínimo del perfil y 4096 MiB como tope, recalculada en cada arranque.
* **Disco**: QCOW2 con `virtio-blk-pci`, `discard=on` y `cache=writeback` (con `QEMU_CACHE=unsafe` es más rápido pero puede corromperse si Android mata QEMU).
* **Firmware/GPU**: UEFI usa `edk2-x86_64-code.fd` como pflash de solo lectura; Kali y Debian arrancan por BIOS. Nunca `-vga none` (GRUB/SeaBIOS se cuelga en *Loading Linux*): usar `-vga std`.
* **Sin KVM**: QEMU emula x86_64 por software (TCG). Con 4 GiB de RAM el invitado recibe ~2 GiB. Usa `termux-wake-lock` antes de un primer arranque o un `apt upgrade` largo.

---

## 🖥️ 8. Escritorio Gráfico (Opcional)

El escritorio vive **dentro del invitado** y el lado host en un paquete aparte. La instalación se hace una sola vez y luego se elige el modo de salida:

```bash
pkg install termux-docker-qemu-x11
termux-docker-qemu ubuntu x11-setup      # instala XFCE dentro del invitado
termux-docker-qemu ubuntu ssh 'sudo reboot'

termux-docker-qemu ubuntu x11 vnc        # VNC en 127.0.0.1:5901 (no necesita Termux:X11)
termux-docker-qemu ubuntu x11 sdl        # ventana con Termux:X11 (virtio-vga-gl)
termux-docker-qemu ubuntu x11 tcp        # puente X11 por socat (el más ligero)
```

* `vnc` no necesita nada del paquete X11: QEMU sirve el framebuffer del invitado.
* `sdl` y `tcp` necesitan `termux-docker-qemu-x11` y la app **Termux:X11** instalada en Android.
* En `tcp`, el invitado usa `source /termux2<os>/x11_env.sh` (exporta `DISPLAY=10.0.2.2:0`).
* El detalle del paquete host (dependencias, `check`/`start`/`stop`, resolución, pantalla completa) está en `termux-docker-qemu-x11.md`.

---

## 🔄 9. Actualizaciones, Persistencia e Instantáneas

* **Actualizar sin perder datos**: `prerm` y `postrm` no borran nada, y el `postinst` no toca discos existentes: si encuentra un `*.qcow2`, avisa *"Existing VM found: <os>"* y sigue sin modificar nada. Para que el propio `pkg` aprovisione un perfil sin preguntas: `TERMUX_DOCKER_QEMU_OS=ubuntu pkg reinstall termux-docker-qemu`. Para empezar de cero, usa `remove <os>`.
* **Instantáneas**: checkpoints internos de QCOW2 que solo guardan los bloques modificados. La VM debe estar detenida.

```bash
termux-docker-qemu ubuntu snapshot antes-de-actualizar
termux-docker-qemu ubuntu snapshots
termux-docker-qemu ubuntu restore antes-de-actualizar
termux-docker-qemu ubuntu snapshot-delete antes-de-actualizar
```

* **`remove`** es la única orden que borra datos: elimina el directorio completo del perfil (disco, seed, credenciales, instantáneas y `known_hosts`) y pide confirmación salvo `--force`. Si la VM está encendida, se niega.
* **Desde 0.9.5 o anterior**: ese `prerm` sí borraba la VM al actualizar; neutralízalo antes del `pkg upgrade` con `: > "$PREFIX/var/lib/dpkg/info/termux-docker-qemu.prerm"`.

---

## 🧯 10. Limitaciones y Problemas Conocidos

* **Alpine es interactivo**: el `.qcow2` se crea antes de `setup-alpine`, así que un instalador abandonado deja el perfil con un disco vacío marcado como "already installed". Recupéralo con `termux-docker-qemu install alpine --force`.
* **Kali y Debian sin 9p ni `stty`**: su kernel cloud no trae los módulos; usa `scp -P 2224/2225` o instala `linux-image-amd64` dentro del invitado.
* **Puertos ocupados**: cada perfil tiene su offset, pero dos instancias del mismo perfil colisionan; cambia los puertos o detén la otra VM.
* **AVX desactivado**: TCG lo emula mal y provoca `Illegal instruction`; `QEMU_CPU=max` solo si se asume el riesgo.
* **`QEMU_CACHE=unsafe`** acelera la escritura, pero puede corromper el `.qcow2` si Android mata QEMU.
* **Rendimiento**: no hay aceleración por hardware; la emulación es por software (TCG). Los tiempos de primer arranque cloud son de decenas de minutos.
