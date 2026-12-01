# Docker Alternatives for Termux

En Termux no se puede ejecutar Docker directamente (requiere kernel features no disponibles sin root). Alternativas:

## udocker (recomendado para contenedores)
- **Package:** `pkg install udocker` (desde ivam3/termux-packages)
- **Qué es:** Ejecuta contenedores Docker en espacio de usuario sin root
- **Cómo funciona:** Usa `proot` o `popen` para simular el aislamiento de contenedores
- **Uso:** Similar a Docker CLI (`udocker run`, `udocker pull`, etc.)
- **Ventaja:** No requiere kernel features, funciona 100% en espacio de usuario

## termux-docker-qemu (recomendado para root real)
- **Package:** `pkg install termux-docker-qemu` (desde ivam3/termux-packages, v1.0.0)
- **Qué es:** Virtualizador multi-SO x86_64 con QEMU: perfiles `alpine`, `ubuntu` (24.04 LTS), `kali` (2026.3) y `debian` (13)
- **Para qué:** Obtener un usuario **root real** (no proot) en Android no rooteado y correr Docker dentro del invitado
- **Cómo funciona:** QEMU emula x86_64 por software (TCG, sin KVM); las imágenes cloud se aprovisionan solas con cloud-init (usuario, contraseña aleatoria, clave SSH, red y Docker)
- **Docker dentro:** `guest-init.sh` instala `docker.io`, habilita el servicio y añade el usuario al grupo `docker` en el primer arranque
- **Uso:**
  - `termux-docker-qemu install <os> [--size GiB] [--force]` — crea y aprovisiona el disco (enciende y apaga la VM; no la deja en marcha)
  - `termux-docker-qemu <os>` — consola serie; `<os> ssh [cmd]` — SSH por clave
  - `termux-docker-qemu list | remove <os>` — estado y borrado
  - `termux-docker-qemu <os> snapshot|snapshots|restore|snapshot-delete` — checkpoints QCOW2
- **Carpeta compartida:** `~/.local/share/termux-docker-qemu/<os>/termux2<os>` ↔ `/termux2<os>` (9p; Kali y Debian no la tienen porque su kernel cloud no trae los módulos)
- **Puertos:** SSH `2222+offset`, HTTP `8080+offset`, FTP `2121+offset`, APP `8000+offset`, SOCKS `1080+offset`, VNC `5900+offset` (offset: alpine 0, ubuntu 1, kali 2, debian 3)
- **Modo gráfico X11:** requiere `pkg install termux-docker-qemu-x11` y la app Termux:X11:
  - `termux-docker-qemu <os> x11-setup` — instala XFCE dentro del invitado (una sola vez)
  - `termux-docker-qemu <os> x11 sdl` — ventana con Termux:X11 + `virtio-vga-gl`
  - `termux-docker-qemu <os> x11 tcp` — puente `socat` TCP:6000 → socket X11 (QEMU en `-nographic`)
  - `termux-docker-qemu <os> x11 vnc` — VNC en `5900+offset` (no necesita el paquete X11)

## proroot (reemplazo directo de proot — sin ptrace)
- **Package:** `pkg install proroot` (desde ivam3/termux-packages)
- **Qué es:** Rootless Linux runtime. Usa LD_PRELOAD + parcheo ELF en vez de ptrace
- **Cómo funciona:** Intercepta syscalls dentro del mismo proceso (sin cambios de contexto)
- **Uso:** `proroot /bin/sh -c 'comando'` (auto-detecta rootfs Ubuntu 24.04)
- **Rootfs:** Ubuntu 24.04 (glibc 2.39) en `$PREFIX/var/lib/proot-distro/containers/proroot/rootfs/`
- **Ventaja:** Rendimiento casi nativo. Node.js, Chromium headless, Python glibc sin cuello de botella
- **Limitaciones:** Solo arm64. glibc > 2.39 no soportado. Código cerrado.

## proot (ligero pero limitado)
- **Qué es:** Reescribe syscalls para simular un directorio raíz falso
- **Package:** Viene con Termux, también `proot-distro` para distribuciones
- **Uso:** `i-HakLab pd alpine` o `proot-distro install ubuntu`
- **Limitaciones:** No es root real, ciertas apps no funcionan, rendimiento reducido

### proot-distro para agentes AI (método legacy)
Antes de la adaptación glibc nativa, los agentes como `opencode` y `claude-code` se ejecutaban dentro de **Alpine Linux** vía `proot-distro`. Aún útil para ciertos casos:

```bash
# Instalar Alpine en proot
proot-distro install alpine

# Ejecutar comando dentro de Alpine
proot-distro login alpine -- <comando>

# Ejecutar opencode dentro de Alpine (método legacy)
proot-distro login alpine -- opencode
```

**Ventajas del método legacy proot:**
- Funciona en cualquier arquitectura (no solo aarch64)
- No requiere compilar helpers C ni tener glibc
- Aislamiento completo del entorno Termux

**Desventajas vs glibc nativo:**
- Rendimiento reducido (overhead de proot)
- Problemas con señales y procesos hijos
- No hay integración directa con el sistema de archivos de Termux
- Mayor latencia en cada invocación

## Comparativa
| Característica | udocker | termux-docker-qemu | proot | proroot |
|---------------|---------|-------------------|-------|---------|
| Root real | ❌ | ✅ (dentro de la VM) | ❌ | ❌ |
| Contenedores Docker | ✅ | ✅ (dentro de la VM) | ❌ | ❌ |
| Rendimiento | Alto | Bajo (emulación QEMU) | Medio | Alto (casi nativo) |
| Overhead por syscall | Variable | Alto | 2 cambios contexto | 0 (en-proceso) |
| Arquitecturas | Todas | Todas | Todas | Solo arm64 |
| Node.js/Chromium | Limitado | Lento | Lento | ✅ Fluido |
| Instalación | `pkg install udocker` | `pkg install termux-docker-qemu` | Nativo | `pkg install proroot` |
| Complejidad | Baja | Media | Baja | Baja |
| Código fuente | Abierto | Abierto | Abierto (GPL) | Cerrado (binarios gratis) |
| Uso recomendado | Contenedores ligeros | Tareas que requieren root real | Entorno Linux básico | Entorno Linux glibc pesado (Node, Chromium, Python) |
