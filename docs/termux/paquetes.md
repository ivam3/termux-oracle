# Gestión de Paquetes en Termux: `pkg` vs `apt` 📦

Una duda recurrente en los canales de soporte es cuándo usar el comando `pkg` y cuándo utilizar `apt`. Aunque ambos interactúan con los mismos repositorios, tienen propósitos y comportamientos distintos en el entorno de Termux.

## El comando `pkg` (El gestor nativo de Termux)
`pkg` es un *wrapper* o envoltorio escrito en Bash desarrollado específicamente para Termux. Invoca internamente a `apt` pero realiza optimizaciones críticas automáticas.

### Ventajas de usar `pkg`:
1. **Actualización automática de fuentes:** Cada vez que ejecutas `pkg install <paquete>`, el script verifica y refresca automáticamente la lista de repositorios locales de manera rápida, previniendo errores de descarga `404`.
2. **Selección automática de espejos:** Elige los servidores réplica (mirrors) más cercanos o disponibles.
3. **Manejo simplificado:** Reduce la necesidad de escribir comandos compuestos largos.

### Comandos Comunes:
* Instalar un paquete: `pkg install <nombre>`
* Desinstalar un paquete: `pkg uninstall <nombre>`
* Buscar un paquete: `pkg search <palabra_clave>`

---

## El comando `apt` (Advanced Package Tool)
`apt` es el gestor clásico heredado de distribuciones Linux de la familia Debian. 

### Características de `apt` en Termux:
* **Mayor control:** Permite realizar operaciones avanzadas como purgar archivos de configuración residuales (`apt purge`), o manejar dependencias de forma quirúrgica.
* **Riesgo de desincronización:** Si ejecutas `apt install <paquete>` sin haber hecho previamente un `apt update`, el comando fallará si las firmas o versiones del repositorio cambiaron en el servidor remoto.

### Comandos Comunes:
* Actualizar lista de repositorios: `apt update`
* Actualizar todo el sistema: `apt upgrade` o `apt full-upgrade`

---

## 📌 La Regla de Oro de i-HakLab
Para evitar la corrupción de dependencias y garantizar que herramientas como `git`, `python`, `fzf` o `gawk` se instalen sin conflictos de firmas en Android:

> **Usa siempre `pkg install` para instalar herramientas individuales y utiliza `apt update && apt upgrade` únicamente durante el mantenimiento general de la terminal.**

---

## 🚀 3. Automatización de Paquetes en i-HakLab: Los Wrappers e Interceptores

El entorno interactivo de **i-HakLab** implementa una capa de automatización inteligente sobre la gestión de paquetes nativa de Termux. Para lograr esto, la suite instala **interceptores o wrappers** en la ruta local del usuario (`~/.local/bin/`) que sustituyen y redirigen las llamadas de comandos de `apt` y `npm`.

Esta arquitectura permite instalar herramientas complejas de ciberseguridad y automatización de forma desatendida sin lidiar con dependencias rotas de Android.

```mermaid
graph TD
    User([Usuario ejecuta comando]) -->|apt install pkg| AptWrapper[~/.local/bin/apt]
    User -->|npm install pkg| NpmWrapper[~/.local/bin/npm]
    
    AptWrapper -->|Detecta Python/Ruby/NodeJS| Redirect[Redirige a pip / gem / npm]
    AptWrapper -->|Nativo de Termux| SystemApt[Ejecuta apt del sistema]
    
    NpmWrapper -->|Resuelve dependencias y NDK| SystemNpm[Ejecuta npm del sistema]
    
    Redirect --> Pkg2Conf[~/.local/libexec/pkg2conf]
    SystemApt --> Pkg2Conf
    SystemNpm --> Pkg2Conf
    
    Pkg2Conf -->|Aplica parches y configuraciones| Config[Entorno configurado y listo]
```

### A. El Wrapper de APT (`~/.local/bin/apt`)
Cuando ejecutas `apt install <herramienta>`, este wrapper intercepta el nombre del paquete:
1. **Redirección Inteligente**: Detecta si el paquete es en realidad un módulo de otro ecosistema. Por ejemplo:
   * Si es un módulo de Python (ej: `sqlmap`, `shodan`, `mvt`, `frida`), cancela el `apt` nativo y lo redirige automáticamente a `python3 -m pip install`.
   * Si es un módulo global de Node.js (ej: `n8n`, `localtunnel`, `claude-code`, `gemini-cli`), lo desvía a `npm install -g`.
   * Si es una gema de Ruby (ej: `bettercap`, `aquatone`), lo redirige a `gem install`.
2. **Ejecución del Sistema**: Si el paquete es nativo, llama al binario original (`/data/data/com.termux/files/usr/bin/apt`).
3. **Fase de Autoconfiguración**: Si la instalación finaliza con éxito y el paquete requiere configuraciones post-instalación de la suite, invoca al orquestador **`pkg2conf`**.

### B. El Wrapper de NPM (`~/.local/bin/npm`)
Muchos módulos globales de Node.js fallan al compilarse en Android por diferencias en la ubicación de librerías del sistema o falta del NDK. El wrapper `npm` corrige esto de antemano:
* **Parseo de argumentos (v3.13.32+)**: separa opciones de paquetes. Cualquier flag (`-g`, `--global`, `--save-dev`, `--omit=dev`, `--registry=...`) se pasa intacto y el orden ya no importa (`npm install pkg -g` == `npm install -g pkg`). Varios paquetes se instalan en una sola llamada y ya no se ejecuta npm una vez por cada argumento.
* **Sin `pushd $HOME`**: las instalaciones locales usan el directorio del proyecto; `npm install` sin paquetes instala sus dependencias (antes no hacía nada) y `npm install -g` sin paquete muestra un error de uso.
* **Resolución de pre-requisitos de `n8n`**: Si instalas `n8n`, el wrapper instala previamente los paquetes nativos `nodejs-lts`, `libsqlite`, `sqlite`, y los módulos globales de compilación `pm2`, `gyp` y `node-gyp`. Además, genera automáticamente `~/.gyp/include.gypi` con variables NDK vacías para anular fallos del compilador.
* **Soporte de `pnpm`**: ejecuta `corepack enable`, `pnpm setup --force --no-modify-path` y configura `package-import-method=copy` (SELinux rechaza hardlinks). No sobrescribe el shim de Corepack en `$PREFIX/bin/pnpm`.
* **Parcheo de código**: Lanza `pkg2conf` al finalizar la instalación.

### C. El Wrapper de PNPM (`~/.local/bin/pnpm`)
Réplica del wrapper de npm para pnpm:
* Mismo parseo de argumentos (opciones vs paquetes, varios paquetes por llamada) y sin `pushd $HOME`.
* Conserva el verbo original (`add`, `remove`, etc.) y normaliza los mismos alias.
* Exporta `PNPM_CONFIG_PACKAGE_IMPORT_METHOD=copy` por defecto.
* Automatiza `n8n` y `open-lovable` y ejecuta `pkg2conf` cuando corresponde.

---

## ⚙️ 4. El Orquestador de Post-Instalación: `pkg2conf` (`~/.local/libexec/pkg2conf`)

El script **`pkg2conf`** es un motor en Bash encargado de parchear el código fuente, crear enlaces simbólicos de configuración y arrancar demonios de forma desatendida tras la instalación de un paquete. 

A continuación se detallan algunos de los parches y configuraciones críticas que realiza de forma automatizada por paquete:

| Paquete / Herramienta | Acción de Automatización Realizada por `pkg2conf` |
| :--- | :--- |
| **`@google/gemini-cli`** | Parchea el archivo `index.js` del módulo `clipboardy` para corregir un fallo en la detección del portapapeles de Android en Termux (reemplaza `===` por `!==` en la lógica de android). |
| **`mvt` (Mobile Verification)** | Resuelve dependencias de criptografía vía `apt` e introduce dos parches: descarga un archivo `base.py` reparado para evitar un error de identación de Python y modifica `adb_device.py` para capturar fallos genéricos al importar conexiones USB en Android. |
| **`neovim` / `vim`** | Crea las carpetas de configuración, descarga una plantilla configurada de plugins y LSPs (`nvim.zip` / `setvim.zip`), la extrae, instala librerías de lenguajes vía npm/pip y ejecuta de forma desatendida la instalación interna de complementos. |
| **`mariadb`** | Realiza una configuración segura automatizada: arranca temporalmente el motor omitiendo las tablas de privilegios (`--skip-grant-tables`), asigna y encripta una clave por defecto para el usuario `root` (`root`), habilita el plugin `mysql_native_password`, y levanta el servicio de forma segura. |
| **`gdb`** | Clona la extensión de análisis gráfico/depuración **`peda`** en las carpetas de la suite y agrega la directiva de carga automática `source` en el archivo local `~/.gdbinit`. |
| **`tmux` / `zsh` / `bash` / `fish`** | Descarga plantillas de configuración y temas de la suite, realiza respaldos de tus archivos anteriores, crea enlaces simbólicos a las rutas activas y clona plugins de autocompletado y colores de manera automatizada. |
| **`apache2` / `phpmyadmin`** | Descarga configuraciones HTTP seguras, borra los archivos por defecto de la ruta del sistema de Termux y los reemplaza por enlaces simbólicos a los archivos de configuración de la suite local (`~/.local/etc/`). |
| **`yt-dlp`** | Genera una plantilla de credenciales en `~/.netrc` y crea un script de intercepción multimedia nativo en `/data/data/com.termux/files/usr/bin/termux-url-opener` basado en `yt-dlp` (formatos de audio/360p/480p/720p/1080p con `-S res:X` y `--merge-output-format mp4`). |
| **`localtunnel`** | Parchea el módulo global reemplazando el archivo `openurl.js` por una versión compatible descargada del servidor para evitar fallos de apertura de enlaces en consola. |
| **`tor` / `privoxy` / `proxychains-ng`** | Vincula las configuraciones a través de enlaces simbólicos y enlaza Privoxy con el puerto socks5 local de Tor (`127.0.0.1:9050`) para enrutar el tráfico de forma automatizada. |

---

## 📦 5. Repositorios Adicionales de Paquetes

Además del repositorio `stable` oficial de Termux, existen repositorios comunitarios que agregan cientos de herramientas, librerías y adaptaciones para Android:

| Repositorio | Descripción | Instalación |
|---|---|---|
| **`termux-x11`** | Paquetes para entornos gráficos X11 en Termux (servidor X, escritorios, GUI toolkit) | `pkg install termux-x11-nightly` |
| **`tur-repo`** (Termux User Repository) | Repositorio comunitario con paquetes científicos, juegos, y herramientas avanzadas | `pkg install tur-repo` |
| **`glibc-repo`** | Paquetes compilados contra glibc (en lugar de bionic) para compatibilidad con Linux estándar | `pkg install glibc-repo` |
| **`root-repo`** | Repositorio root: paquetes experimentales y que requieren permisos elevados | `pkg install root-repo` |
| **`x11-repo`** | Repositorio de aplicaciones y librerías gráficas X11 | `pkg install x11-repo` |

### Paquetes de infraestructura disponibles

| Paquete | Propósito |
|---|---|
| `termux-am`, `termux-am-socket` | Gestión de actividades y servicios de Android |
| `termux-api`, `termux-api-static` | API de Android desde terminal (cámara, sensores, etc.) |
| `termux-apt-repo` | Creación de repositorios apt personales |
| `termux-auth` | Autenticación biométrica y de contraseña |
| `termux-core`, `termux-core-static` | Librerías base del ecosistema Termux |
| `termux-create-package` | Empaquetado de paquetes .deb para Termux |
| `termux-desktop-xfce` | Configura e instala el entorno gráfico XFCE4 para Termux-X11 |
| `termux-docker-qemu` | Crea MV Linux x86_64 (Alpine, Ubuntu, Kali, Debian) vía QEMU para obtener usuario root real sin proot |
| `termux-elf-cleaner` | Limpieza de binarios ELF para compatibilidad Android |
| `termux-exec`, `termux-exec-glibc`, `termux-exec-static` | Soporte de ejecución de scripts shebangs |
| `termux-gui-bash`, `termux-gui-c`, `termux-gui-package`, `termux-gui-pm` | Bindings de GUI nativa de Termux |
| `termux-install` | Instalador de paquetes .deb offline |
| `termux-keyring` | Llaves GPG para verificación de paquetes |
| `termux-licenses` | Licencias de paquetes Termux |
| `termux-services` | Gestión de servicios (init.d style) |
| `termux-tools` | Herramientas base de Termux (termux-info, termux-setup, etc.) |
| `udocker` | Docker para Termux sin necesidad de root (ejecuta contenedores en espacio de usuario) |

---

### `termux-create-package` — Creación de paquetes .deb

`termux-create-package` es la herramienta oficial de Termux para construir paquetes `.deb` compatibles con el ecosistema. Reemplaza el uso directo de `dpkg-deb --build` al manejar automáticamente el prefijo de instalación, la estructura DEBIAN y la compresión.

**Instalación:**
```bash
pkg install termux-create-package
```

**Uso básico:**
```bash
termux-create-package [opciones] manifiesto.json
```

**Opciones:**

| Opción | Descripción |
|---|---|
| `manifiesto` | Archivo YAML o JSON con la descripción del paquete (requerido) |
| `--control-files-dir DIR` | Directorio con scripts de control (postinst, preinst, prerm, postrm). Default: directorio actual |
| `--deb-dir DIR` | Directorio donde crear el `.deb`. Default: directorio actual |
| `--deb-name NOMBRE` | Nombre del archivo `.deb`. Default: `{Package}_{Version}_{Architecture}.deb` |
| `--files-dir DIR` | Directorio con los archivos del paquete. Default: relativo al directorio actual |
| `--prefix PREFIX` | Prefijo de instalación en el sistema destino. Default: `$PREFIX` |
| `--pkg-arch ARQ` | Arquitectura del paquete. Default: del manifiesto |
| `--pkg-version VER` | Versión del paquete. Default: del manifiesto |
| `--yaml` | Forzar interpretación del manifiesto como YAML |
| `-v` | Verbosidad (`-v` = INFO, `-vv` = DEBUG) |

**Estructura del manifiesto (JSON):**
```json
{
  "name": "mi-paquete",
  "version": "1.0.0-1",
  "arch": "all",
  "maintainer": "Nombre <email>",
  "depends": ["python", "git"],
  "suggests": [],
  "description": "Descripción del paquete",
  "files": {
    "script.sh": "bin/script.sh"
  }
}
```

**Estructura de directorios esperada:**
```
mi-paquete/
├── manifiesto.json         # Manifiesto del paquete
├── postinst                # Script post-instalación (opcional)
├── preinst                 # Script pre-instalación (opcional)
├── prerm                   # Script pre-remoción (opcional)
├── postrm                  # Script post-remoción (opcional)
└── script.sh               # Archivo que se empaqueta
```

**Ejemplo completo:**
```bash
mkdir -p ~/proyectos/mi-paquete
cd ~/proyectos/mi-paquete

# Crear el script que queremos empaquetar
cat > saludo.sh << 'EOF'
#!/data/data/com.termux/files/usr/bin/bash
echo "¡Hola desde mi paquete!"
EOF
chmod +x saludo.sh

# Crear el manifiesto (mapea saludo.sh → bin/saludo.sh en $PREFIX)
cat > manifiesto.json << 'EOF'
{
  "name": "mi-paquete",
  "version": "1.0.0-1",
  "arch": "all",
  "maintainer": "Tu Nombre <email@ejemplo.com>",
  "depends": ["bash"],
  "description": "Paquete de ejemplo"
}
EOF

# Construir el .deb (--files-dir . busca saludo.sh en el dir actual)
termux-create-package --files-dir . manifiesto.json

# Inspeccionar el resultado
dpkg-deb --info mi-paquete_1.0.0-1_all.deb
dpkg-deb --contents mi-paquete_1.0.0-1_all.deb
```

**Notas importantes:**
- `files` en el manifiesto mapea `"ruta/en/origen"` → `"ruta/relativa/a/\$PREFIX"`. No incluyas el prefijo en la ruta destino.
- Los scripts de control (`postinst`, `preinst`, `prerm`, `postrm`) deben tener shebang (`#!/data/data/com.termux/files/usr/bin/bash`) y permisos de ejecución.
- Si `--control-files-dir` no se especifica, busca los scripts en el directorio actual.
- Si `--files-dir` no se especifica, las rutas en `files` son relativas al directorio actual.
- Usar `--deb-dir` para organizar la salida en un directorio separado.
- Para inspeccionar un `.deb` existente: `dpkg-deb --info paquete.deb` y `dpkg-deb --contents paquete.deb`.

---

## 🐍 6. Paquetes Python Precompilados para Android (vía `apt`/`pkg`)

Muchos módulos de Python requieren compilación en C/C++ que puede fallar en Android o tardar horas. Los siguientes paquetes ya están adaptados (compilados para ARM64/aarch64) y disponibles directamente desde los repositorios de Termux. Al instalarlos con `pkg install`, evitas compilar desde código fuente:

### Repositorio `stable` (oficial Termux)

```
python-apsw
python-apt
python-bcrypt
python-brotli
python-cmake
python-contourpy
python-cryptography
python-ensurepip-wheels
python-greenlet
python-grpcio
python-lameenc
python-libsass
python-llvmlite
python-lxml
python-msgpack
python-numpy
python-numpy-static
python-onnxruntime
python-pillow
python-psutil
python-pyarrow
python-pycryptodomex
python-pynvim
python-pyppmd
python-ruff
python-sabyenc3
python-skia-pathops
python-static
python-tflite-runtime
python-tkinter
python-tldp
python-torch
python-torch-static
python-torchaudio
python-torchcodec
python-torchvision
python-trash-cli
python-xcbgen
python-xlib
python-yt-dlp
python2
python2-static
```

### Repositorio `tur-repo` / `tur-packages` (comunitario)

```
python-cairo
python-fitsio
python-future
python-is-python3.7
python-is-python3.8
python-is-python3.9
python-is-python3.10
python-is-python3.11
python-kivy
python-mitmproxy-wireguard
python-opengl
python-pandas
python-polars
python-polars-runtime-32
python-polars-runtime-64
python-polars-runtime-compat
python-pygame
python-pywavelets
python-scikit-image
python-scipy
python-scipy-2
python-scipy-static
python-seledroid
python-selenium-is-seledroid
python-tiktoken
python-tls-client
python-tokenizers
python2-numpy
python2-numpy-static
python2-scipy

# Versiones específicas de Python 3
python3.7, python3.7-static, python3.7-tkinter, python3.7-cross
python3.8, python3.8-static, python3.8-tkinter, python3.8-cross
python3.9, python3.9-static, python3.9-tkinter, python3.9-cross
python3.10, python3.10-static, python3.10-tkinter, python3.10-cross
python3.11, python3.11-static, python3.11-tkinter, python3.11-cross
```

### Repositorio `termux-x11` (gráficos)

```
opencv-python
python-opencv-python
python-pyqtwebengine
python-qscintilla
python-xapp
```

### Repositorio `glibc-repo` (compatibilidad Linux)

```
python-glibc
python-glibc-static
python-pip-glibc
python-py3c-glibc
python-xcbgen-glibc
```

> [!TIP]
> Antes de instalar paquetes de repositorios adicionales, habilítalos con:
> ```bash
> pkg install tur-repo x11-repo termux-x11-nightly glibc-repo
> pkg update
> ```

---

## 🛠️ 7. Estudio de Caso: Adaptación de `cactus` y `huggingface` a Termux

Este caso documenta el proceso completo de empaquetar dos herramientas de IA (el motor **Cactus** y la librería cliente **huggingface_hub**) para el repositorio de i-Haklab, incluyendo los retos encontrados con Python 3.14, wheels de Android y el pipeline de `termux-create-package`.

### Decisiones de diseño

*   **Instalación GLOBAL (sin venv):** Tanto `cactus` como `huggingface` instalan sus dependencias Python con `pip install` global (sin virtualenv), usando los paquetes `python-numpy`, `python-torch`, `python-tokenizers`, etc. del repositorio de Termux vía `apt` (declarados en `depends` de `manifest.json`). Esto evita duplicar binarios pesados (~numerosos MB) dentro de cada venv.
*   **Sin wrappers:** Se instalan los binarios directos en `$PREFIX/bin`. Como pip instala scripts en `$PREFIX/lib/bin`, el `postinst` crea enlaces `ln -sf ../lib/bin/cactus $PREFIX/bin/cactus` (y lo análogo para `huggingface-cli` / `hf`).
*   **`huggingface` como paquete independiente:** Aunque `huggingface_hub` se necesita principalmente para `cactus`, se empaqueta como su propio `.deb` del que `cactus` declara dependencia. Así es reutilizable por otras herramientas de IA.

### Retos y soluciones

| Reto | Causa | Solución |
|---|---|---|
| `hf-xet` sin wheel en aarch64 | huggingface_hub 1.27.0 declara `hf-xet` como dependencia dura en aarch64; no hay wheel para Termux y `pip` intenta compilarlo con Rust/maturin → se cuelga | Instalar con `pip install --no-deps huggingface_hub` y agregar las deps puras (click, filelock, fsspec, packaging, pyyaml, tqdm, typing-extensions) una a una |
| `hf_xet` roto en Python 3.14 | Error `_Py_FalseStruct` | Exportar `HF_HUB_DISABLE_XET=1` vía `${PREFIX}/etc/profile.d/huggingface.sh` (creado por `postinst`, eliminado por `postrm` con `rm -f`) para forzar descargas HTTP clásicas |
| `transformers==5.5.4` exige `tokenizers<=0.23.0` | Chequeo en runtime de `dependency_versions_table.py`; el `python-tokenizers` de apt es 0.23.1 | Parche idempotente del archivo con heredoc Python usando `importlib.util.find_spec` (NUNCA `import transformers`, crashea en instalación limpia): relaja a `tokenizers>=0.22.0`. Se re-aplica tras cada reinstalación |
| `requires-python = ">=3.10,<3.14"` en Cactus | El CLI bloquea Python 3.14 (el de Termux) | `sed -i` en `python/pyproject.toml` durante el `postinst` |
| `httpcore` antiguo incompatible con Python 3.14 | Versionado estricto | Forzar `pip install "httpcore>=1.0.9"` antes de las demás deps |
| `termux-create-package` con manifiesto JSON y `files` mixtos | `UnboundLocalError` con ciertas combinaciones de `--files-dir` / `files` | Usar el manifiesto JSON con claves `files` que mapean `README.md` → `usr/share/doc/<pkg>/README.md`, y scripts de control (postinst/postrm) en el mismo directorio. Ejecutar `termux-create-package manifest.json` desde dentro de `packages/<pkg>/` (sin flags: el `--files-dir` solo, sin el de control, dispara el bug) |
| `executable's TLS segment is underaligned: alignment is 8, needs to be at least 64 for ARM64 Bionic` | `bin/run` y `bin/transcribe` no se descargan: el CLI los **compila localmente** (auto-build `resolve_binary` → `build_binary`) y salen con TLS `p_align` 8, que el linker Bionic ARM64 rechaza | Paso `6b` en el `postinst`: compilar ambos binarios con `build_binary(name, lib, sdl2=([],[]))` contra `libcactus_engine.a` y aplicarles `termux-elf-cleaner` (TLS → 64 + quita `DF_1_*` no soportados). Añadir `termux-elf-cleaner` a `depends` |
| `termux-elf-cleaner` y `--api-level` | La flag asume una versión mínima de Android y el `postinst` correría distinto en dispositivos viejos | Llamarlo **SIN `--api-level`** (default = 21): el fix del TLS es incondicional en el código y para estos binarios 21/24/33 producen un ELF byte-idéntico (no traen `DT_AARCH64_PAC/BTI`) |
| `cactus download Cactus-Compute/needle` rechaza el bundle prebuilt | El validador `validate_extracted_bundle` (`cactus/cli/utils.py`) exige `tokenizer.json` como sidecar **para todos** los bundles; un modelo con tokenizer SentencePiece (p. ej. `needle`) trae `tokenizer.model` + `vocab.txt`, no `tokenizer.json` → rechaza el zip, cae a build local, y ese transpile es **imposible** para arquitecturas ausentes de `transformers` (5.5.4 no contiene `needle`) | Paso `2b` en el `postinst`: parche idempotente del validador — para `tokenizer_type=sentencepiece` exige `special_tokens.json` + `tokenizer.model`; para el resto mantiene `tokenizer.json` (+`merges.txt` si `bpe`). Verificado end-to-end: `cactus download Cactus-Compute/needle` → `Ready at .../needle-cq4` y `cactus run` genera on-device (~177 tok/s) |

### Pipeline de construcción

```bash
# Estructura por paquete (packages/cactus y packages/huggingface)
packages/<pkg>/
├── manifest.json          # name, version, arch:all, depends, files
├── postinst                # instala deps, clona/build upstream, binarios, fixer
├── postrm                  # limpieza (ej. profile.d/huggingface.sh)
└── README.md               # docs instaladas en usr/share/doc/<pkg>/

# Build del .deb (desde dentro de packages/<pkg>, sin flags)
cd packages/cactus && termux-create-package manifest.json
cd packages/huggingface && termux-create-package manifest.json

# Validación end-to-end en el dispositivo
pkg install ./cactus_2.0.1-3_all.deb ./huggingface_1.27.0-1_all.deb
cactus convert Cactus-Compute/needle        # → "Model converted and ready"
cactus run Cactus-Compute/needle
huggingface-cli whoami
```

### Lecciones aprendidas

*   **`pip` cuelga silenciosamente** al intentar compilar deps sin wheel (Rust, C extensions). Siempre acotar con `timeout ${PIP_TIMEOUT} pip install ...` y marcar el paso como opcional (`warn` en vez de `err`) cuando no es crítico para el flujo principal.
*   **Un paquete de IA puede fallar parcialmente sin invalidar el resto:** en `cactus`, si el *convert stack* (sentencepiece/protobuf/transformers) falla o expira, solo `cactus convert` queda inoperante; los demás subcomandos funcionan igual. El `postinst` lo maneja con `if ...; then ok; else warn; fi`.
*   **Los scripts pip quedan en `$PREFIX/lib/bin`** (no en `$PREFIX/bin`). Verificar con `command -v` y enlazar con `ln -sf` cuando el binario no esté ya en `$PREFIX/bin`.
*   **Los `postinst`/`postrm` deben ser idempotentes y re-parsearse de forma segura** tras reinstalaciones (los parches con aceptan "already patched").
*   **`termux-create-package` busca los scripts de control en el directorio actual** si no se pasa `--control-files-dir`. Mantener `manifest.json`, `postinst` y `postrm` juntos en `packages/<pkg>/`. El directorio `DEBIAN/` (layout clásico de Debian) **no lo usa** esta herramienta — genera el control.tar desde el manifiesto —, así que se elimina para evitar archivos obsoletos.
*   **Los manifiestos se llaman `manifest.json`** (corrigiendo el typo `manifiest.json`): `updateAIpkg` y los comandos de build apuntan al nombre nuevo.
*   **Los binarios nativos de un CLI de IA pueden compilarse en el dispositivo** con el toolchain de Termux y aun así quedar con TLS mal alineado; `termux-elf-cleaner` es la pieza oficial que normaliza esos binarios (los deps del manifiesto deben incluir el paquete `termux-elf-cleaner`).
*   **Los bugs de descarga/validación de bundles viven en el lado Python de cactus** (`cactus/cli/utils.py`), que se instala en `$HOME/.local/share/cactus/` — **fuera** de `packages/`. Cualquier fix de ese código no queda en el `.deb`: debe re-aplicarse como parche idempotente del `postinst` en cada instalación (paso `2b`, con veredicto `patched`/`already patched`/`PATTERN NOT FOUND` para no romper la instalación si upstream cambia el código).

