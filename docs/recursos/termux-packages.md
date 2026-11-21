# Termux-Packages: repositorio de herramientas adaptadas para Android 📦

> ⚠️ **Desambiguación**: Este documento describe el repositorio **personal** de Ivam3 (`ivam3/termux-packages`), fuente de instalación del ecosistema i-HakLab.
>
> **NO confundir** con el proyecto **oficial** `termux/termux-packages` (el repositorio oficial de paquetes de Termux, build environment y empaquetado), documentado en [docs/termux/wiki-oficial/](../termux/wiki-oficial/). Ambos comparten el mismo nombre pero son proyectos distintos.

**Termux-Packages** es el repositorio personalizado de **Ivam3** que ofrece más de 110 paquetes, herramientas y frameworks de ciberseguridad, desarrollo y automatización adaptados (compilados/configurados) para ejecutarse nativamente en **Termux/Android**. Es la fuente principal de instalación del ecosistema **i-HakLab**.

## ¿Qué resuelve?

Muchas herramientas de Linux no están disponibles en los repositorios oficiales de Termux, o los binarios precompilados no son compatibles con ARM64/Bionic. Termux-Packages resuelve esto proporcionando:

- Paquetes `.deb` compilados o configurados específicamente para Android/Termux.
- Parches y adaptaciones necesarias para que las herramientas funcionen sin `proot`.
- Scripts de post-instalación (`pkg2conf`) que configuran automáticamente cada herramienta.
- Integración con los wrappers `apt`/`npm`/`pnpm` de i-HakLab.

## Agregar el repositorio a APT

Para añadir termux-packages como fuente de paquetes en Termux, ejecuta:

```bash
# Instalar dependencias
pkg install gnupg

# Crear directorio de fuentes
mkdir -p "$PREFIX/etc/apt/sources.list.d"

# Descargar la lista de paquetes
curl -s https://raw.githubusercontent.com/ivam3/termux-packages/gh-pages/ivam3-termux-packages.list \
  -o "$PREFIX/etc/apt/sources.list.d/ivam3-termux-packages.list"

# Descargar e instalar la clave GPG
curl -fsSL "https://raw.githubusercontent.com/ivam3/termux-packages/gh-pages/dists/stable/public_key.gpg" \
  | gpg --dearmor | tee "$PREFIX/etc/apt/trusted.gpg.d/ivam3.gpg" >/dev/null

# Actualizar repositorios
pkg update
```

O en un solo comando:

```bash
yes | pkg install gnupg && \
mkdir -p "$PREFIX/etc/apt/sources.list.d" && \
curl -s https://raw.githubusercontent.com/ivam3/termux-packages/gh-pages/ivam3-termux-packages.list \
  -o "$PREFIX/etc/apt/sources.list.d/ivam3-termux-packages.list" && \
curl -fsSL "https://raw.githubusercontent.com/ivam3/termux-packages/gh-pages/dists/stable/public_key.gpg" \
  | gpg --dearmor | tee "$PREFIX/etc/apt/trusted.gpg.d/ivam3.gpg" >/dev/null && \
pkg update
```

## Cobertura actual

- **113 paquetes** con README individual dentro de `packages/<paquete>/README.md`, incluido **xapt-management 2.0.0**.
- **i-HakLab** aparece como proyecto principal del ecosistema en la tabla.
- Cada README documenta instalación, uso, dependencias y atribución del proyecto upstream.
- La tabla principal enlaza los README con URLs absolutas del tipo
  `https://github.com/ivam3/termux-packages/blob/gh-pages/packages/<paquete>/README.md`.
  Así los enlaces siguen funcionando cuando el README se copia entre las ramas
  `gh-pages` y `main`.

> `ransomux` permanece fuera de la tabla principal hasta que su autor publique la
> actualización correspondiente. Su directorio puede existir en el repositorio,
> pero no se presenta como paquete recomendado.

## Paquetes destacados

La siguiente tabla es una selección; la lista completa y actualizada está en el
[README del proyecto](https://github.com/ivam3/termux-packages/blob/gh-pages/README.md).

| Categoría | Paquetes |
|-----------|----------|
| **IA y agentes** | `antigravity-cli`, `claude-code`, `codebuff`, `freebuff`, `hermes-agent`, `mimocode`, `mistral-vibe`, `muse-code`, `openclaw`, `opencode`, `opencode-v2`, `zcode`, `cactus`, `engram`, `huggingface`, `omniroute` |
| **Pentesting y explotación** | `metasploit-framework`, `exploitdb`, `beef`, `aircrack-ng`, `hydra-gtk`, `hashcat`, `johntheripper`, `kerbrute`, `ntlmrelayx`, `penelope`, `quack`, `routersploit`, `slowhttptest`, `websploit` |
| **OSINT y redes** | `amass`, `finalrecon`, `geo-recon`, `ghunt`, `osintgram`, `recon-ng`, `recondog`, `sherlock`, `sublist3r`, `dnsenum`, `enum4linux`, `enum4linux-ng`, `ipgeolocation`, `infoga` |
| **Android** | `adbfastboot`, `androidsdk-cli`, `apktool`, `apksigner`, `appshark`, `axmlprinter2`, `dex2jar`, `phonesploit`, `xml2axml` |
| **Web** | `burpsuite`, `fuzzdb`, `gobuster`, `nikto`, `vulnx`, `whatweb`, `wpscan`, `zaproxy` |
| **Forense e ingeniería inversa** | `binwalk`, `exif`, `ghidra`, `rea`, `shc`, `stegsnow`, `unshc` |
| **Utilidades y entorno** | `botgram`, `code-server`, `converter`, `embed`, `git-filter-repo`, `markdown-viewer`, `ngrok`, `openjdk-21`, `ovh-ttyrec`, `proroot`, `putty`, `termux-desktop-bspwm`, `termux-desktop-xfce`, `termux-docker-qemu` |
| **Proyectos del ecosistema** | `i-HakLab`, `xapt-management` |

Para la lista completa, consulta el [README del proyecto](https://github.com/ivam3/termux-packages) o la documentación individual en [herramientas/](herramientas/README.md).

## Enlaces

- Repositorio: [github.com/ivam3/termux-packages](https://github.com/ivam3/termux-packages)
- README principal: [README en gh-pages](https://github.com/ivam3/termux-packages/blob/gh-pages/README.md)
- DeepWiki: [deepwiki.com/ivam3/termux-packages](https://deepwiki.com/ivam3/termux-packages)
- Grupo de soporte: [t.me/Ivam3by_Cinderella](https://t.me/Ivam3by_Cinderella)
