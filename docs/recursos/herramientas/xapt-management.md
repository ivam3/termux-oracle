# xapt-management

> Interfaz gráfica Tkinter para APT en Termux, integrada en el ecosistema i-HakLab.

## ¿Qué es xapt-management?

`xapt-management` —comercializado como **Xapt**— es una interfaz gráfica para
`apt` en Termux. Permite buscar, inspeccionar y administrar paquetes desde un
entorno de escritorio X11 sin escribir comandos manualmente.

Xapt es deliberadamente **solo GUI**: no intenta sustituir la CLI de `apt`. La
interfaz traduce las acciones a los mismos comandos de APT y ejecuta el
`apt`/`apt-cache` reales de Termux, por lo que sigue siendo válido usar `pkg` o
`apt` desde la terminal.

Versión documentada: **2.0.0**.

## ¿Para qué es útil?

- Evita errores al escribir operaciones destructivas como `remove`, `purge` o
  `autoremove`.
- Hace legible la salida de APT en pantallas pequeñas.
- Permite localizar paquetes por nombre o resumen sin recordar el nombre exacto.
- Reúne instalación, actualización, dependencias, archivos instalados y log de
  APT en una sola ventana.
- Mantiene la interfaz responsive mientras APT trabaja, gracias a las
  operaciones en hilos separados.

## Características actuales

- Lista completa del índice APT con versión, estado y resumen.
- **Buscador** por nombre o resumen del paquete.
- Filtros **All packages**, **Installed** y **Upgradable**.
- Panel de detalles con pestañas **Details**, **Dependencies** y **Files**.
- Acciones:
  - Install
  - Remove
  - Purge
  - Update
  - Upgrade
  - Autoremove
  - Clean
  - Hold / Unhold
- Log de salida de APT con resaltado de comandos, errores y operaciones
  completadas.
- Cancelación de la operación activa, incluyendo la terminación del grupo de
  procesos de APT.
- Temas de Tkinter/ttk seleccionables (`clam`, `alt`, `default`, `classic`).
- La barra de búsqueda permanece visible en orientación horizontal; el panel de
  detalles y el log se compactan para dejar espacio a la tabla y al buscador.

## Requisitos

- Termux con `x11-repo`.
- `python` y `python-tkinter`.
- Un servidor X11, como Termux:X11 o Xwayland.
- Un escritorio X11: Xfce, Fluxbox, Openbox, LXQt, MATE, bspwm, etc.

Tkinter se eligió frente a GTK por su menor huella en Termux: Tkinter/Tk ocupa
alrededor de 8 MB, mientras que GTK4, libadwaita y PyGObject añaden decenas de
megabytes. Xapt no necesita compositor ni motor de temas GTK.

## Instalación

### Paquete de Termux (recomendado)

Añade el repositorio de i-HakLab:

```bash
pkg install gnupg
mkdir -p "$PREFIX/etc/apt/sources.list.d"
curl -fsSL https://raw.githubusercontent.com/ivam3/termux-packages/gh-pages/ivam3-termux-packages.list \
  -o "$PREFIX/etc/apt/sources.list.d/ivam3-termux-packages.list"
curl -fsSL https://raw.githubusercontent.com/ivam3/termux-packages/gh-pages/dists/stable/public_key.gpg \
  | gpg --dearmor > "$PREFIX/etc/apt/trusted.gpg.d/ivam3.gpg"
```

Antes de instalar Xapt, habilita el repositorio X11 y Tkinter:

```bash
pkg install x11-repo
pkg update
pkg install python-tkinter
pkg install xapt-management
```

`python-tkinter` se publica en el repositorio X11, no en el repositorio
principal. El `preinst` del paquete verifica `x11-repo`, `x11.list` y Tkinter;
si falta alguno, se detiene y muestra estos comandos en lugar de dejar un error
`unmet dependencies`. No agregues `x11.list` manualmente: `x11-repo` instala la
lista, el mirror y la integración con el keyring correctamente.

Después inicia Termux:X11 y ejecuta:

```bash
xapt
```

### Desde el código fuente

```bash
git clone https://github.com/ivam3/xapt-management.git
cd xapt-management
python main.py
```

## Uso

1. Abre Xapt desde el menú del escritorio o con `xapt`.
2. Escribe en **Search** para filtrar por nombre o resumen.
3. Usa **Show** para limitar la lista a todos, instalados o actualizables.
4. Selecciona un paquete para cargar sus detalles, dependencias y archivos.
5. Usa los botones de acción:
   - **Install**: instala el paquete seleccionado.
   - **Remove**: elimina el paquete y conserva la configuración.
   - **Purge**: elimina el paquete y su configuración.
   - **Update**: actualiza el índice APT.
   - **Upgrade**: actualiza todos los paquetes instalados.
   - **Autoremove**: retira dependencias que ya no se necesitan.
   - **Clean**: limpia la caché de APT.
   - **Hold / Unhold**: fija o libera la versión de un paquete.
   - **Cancel operation**: cancela la operación activa.
6. Revisa el resultado en **APT output**.

## Buscador y filtros

El buscador está en la barra superior, entre el subtítulo y la tabla:

```text
Search: [........................]  Show: [All packages ▼]  [Refresh]
```

- Busca tanto en el nombre como en el resumen.
- `Ctrl+F` enfoca el campo de búsqueda.
- El contador inferior muestra `X of Y packages`.
- El filtro `Installed` y `Upgradable` se puede combinar con la búsqueda.

La fila del buscador tiene altura fija para que no desaparezca en ventanas bajas
u orientación horizontal. No es necesario forzar la pantalla a vertical.

## Atajos de teclado

| Atajo | Acción |
|---|---|
| `Ctrl+F` | Enfocar el buscador. |
| `F5` | Actualizar el índice de paquetes. |
| `Ctrl+Q` | Cerrar Xapt. |

## Arquitectura

```text
xapt-management/
├── main.py          # Interfaz Tkinter y bucle de eventos
├── xapt_core.py     # Procesos APT, parseo y operaciones
├── requirements.txt # Sin dependencias pip: solo stdlib y Tkinter
├── .deb/            # Empaquetado, lanzador y recursos
└── README.md
```

`main.py` no construye cadenas de shell: las acciones se pasan como listas de
argumentos a `xapt_core.AptService`, que centraliza la ejecución, cancelación,
captura de salida y manejo de errores. El paquete de `termux-packages` clona el
upstream en `${HOME}/.local/share/xapt-management` e instala el lanzador
`xapt-management`; el comando histórico `xapt` queda como enlace de
compatibilidad. Ambos ejecutan `python main.py` desde ese directorio.

## Limitaciones y consideraciones

- Requiere un entorno X11 funcional; no está pensado para la terminal pura.
- No sustituye a `apt` ni ofrece una API de línea de comandos.
- No se debe ejecutar otra operación de APT mientras Xapt trabaja.
- Las operaciones destructivas deben revisarse antes de confirmarlas.
- Las operaciones que requieren privilegios siguen las restricciones normales de APT en Termux.

## Solución de problemas

### `xapt: command not found`

Comprueba que el repositorio está configurado y reinstala:

```bash
pkg update
pkg install xapt-management
```

### `No module named tkinter`

```bash
pkg install python-tkinter
```

### La ventana no abre

Inicia Termux:X11 primero y verifica `DISPLAY`:

```bash
echo "$DISPLAY"
xapt
```

### APT está bloqueado

Otra instancia de APT está trabajando. Ciérrala o espera. Si el bloqueo quedó
obsoleto, reinicia Termux y vuelve a intentar.

### Una operación parece colgada

Usa **Cancel operation** o `Ctrl+C` en la terminal que lanzó Xapt. La siguiente
operación comienza con un proceso APT limpio.

## Enlaces

- Repositorio: [github.com/ivam3/xapt-management](https://github.com/ivam3/xapt-management)
- Documentación: [README de Xapt](https://github.com/ivam3/xapt-management/blob/main/README.md)
- Repositorio de paquetes: [github.com/ivam3/termux-packages](https://github.com/ivam3/termux-packages)
- Soporte: [t.me/Ivam3_Bot](https://t.me/Ivam3_Bot)

---
*Xapt es una herramienta de conveniencia para quienes prefieren una interfaz
gráfica; la CLI de APT sigue siendo la referencia para automatización y scripts.*
