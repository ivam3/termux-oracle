# Control de pantalla por ADB: ver, interactuar y grabar

Método para que un agente de IA **observe la pantalla de un Android, escriba en ella y grabe video**, desde Termux, sin root, sin apps de espejo y sin OCR.

Aplica a cualquier agente (OpenCode, Claude Code, Cline, Codex…). No depende de i-HakLab.

---

## 0. Modelo mental

Hay tres canales y un cuarto que evita depender de los píxeles:

| Canal | Comando | Devuelve |
|---|---|---|
| **Leer** | `screencap` | una imagen del framebuffer |
| **Escribir** | `input text` / `input keyevent` / `input tap` / `input swipe` | nada (efecto en la UI) |
| **Grabar** | `screenrecord` | un MP4 con lo que ocurra mientras corre |
| **Consultar** | `dumpsys`, `ps`, `/proc`, `uiautomator dump` | texto: foco, actividad, procesos, árbol de vistas |

Reglas que se derivan de esto:

1. **No hay streaming.** El agente ve *muestras* en los momentos en que captura. Nada ocurre "en vivo".
2. **Nunca escribir a ciegas.** Toda acción de escritura va precedida de una captura o de una consulta de foco.
3. **Para saber si algo terminó, consulta estado, no píxeles.** Un `sleep` largo es siempre peor que esperar una condición real (sección 5).
4. **Las capturas contienen la pantalla completa**, incluidos datos privados. Son material sensible (sección 8).

---

## 1. Requisitos y conexión

```bash
pkg install android-tools ffmpeg
adb version
```

- **Depuración inalámbrica** (Android 11+): `adb pair IP:PUERTO_DE_PAREJA` una sola vez con el código de 6 dígitos; después solo `adb connect IP:PUERTO_DE_CONEXION`.
- **Android 10 o anterior**: conexión USB inicial + `adb tcpip 5555`, luego `adb connect IP:5555`.
- La pantalla debe estar **encendida y desbloqueada**. Con el equipo bloqueado, `screencap` devuelve el lockscreen, no lo que interesa.
- Mantenerla despierta durante una grabación: `adb shell svc power stayon true` (desactivar con `svc power stayon false`).

### El puerto cambia

El puerto de conexión **se regenera** cada vez que se reinicia el servicio de depuración inalámbrica (reinicio del equipo, apagado de la depuración, cambio de red). El síntoma es `Connection refused` o `adb devices` vacío, sin que se hayan perdido las claves de pareja.

```bash
adb devices                       # vacío o "offline"
adb connect IP:PUERTO             # el que muestre Ajustes > Depuración inalámbrica
```

Solo hay que volver a emparejar si el equipo olvidó las claves (por ejemplo tras borrar datos de Ajustes). Si el puerto de pareja ya no aparece, el dispositivo no está desemparejado: basta con el puerto de conexión.

### Varios dispositivos

```bash
adb devices                                   # lista
adb disconnect IP:PUERTO_FANTASMA             # limpia entradas "offline"
adb -s IP:PUERTO shell ...                    # fija el destino
export ANDROID_SERIAL=IP:PUERTO               # alternativa por variable
```

Una entrada `offline` de una sesión anterior hace fallar comandos que esperan un único dispositivo. Desconéctala antes de empezar.

### Comprobación previa

```bash
bash ~/.agents/skills/termux-oracle/scripts/adb-look.sh --check
```

Devuelve dispositivos, foco, orientación, resolución y estado de pantalla. Si algo no cuadra, se corrige **antes** de escribir o grabar.

---

## 2. Ver la pantalla

### 2.1 Captura

```bash
adb exec-out screencap -p > pantalla.png
```

Variante equivalente, útil cuando `exec-out` corrompe el binario (ocurre en algunos fabricantes por la traducción de saltos de línea):

```bash
adb shell screencap -p /sdcard/.captura.png
adb pull /sdcard/.captura.png pantalla.png
adb shell rm -f /sdcard/.captura.png
```

`exec-out` no pasa por el shell del dispositivo, así que no altera los bytes; es la opción por defecto. La variante con archivo intermedio es el plan B.

### 2.2 Preparar la imagen para el modelo

Un PNG de 1080×2408 es enorme y aporta poco. Reducir antes de leer:

```bash
ffmpeg -y -v error -i pantalla.png -vf scale=420:-1 pantalla.jpg
```

420 px de ancho basta para leer texto de terminal, títulos, botones y diálogos. Para pantallas con texto muy pequeño (ajustes, código), subir a 640 px.

El agente lee el JPG como imagen. **No hace falta OCR**: la imagen permite distinguir un texto cortado, un botón deshabilitado o un diálogo a medio pintar, cosas que un OCR no reporta.

### 2.3 Protocolo de captura

| Momento | Para qué |
|---|---|
| Antes de escribir | confirmar que la ventana con foco es la esperada |
| Después de cada acción | confirmar que ocurrió lo previsto |
| Antes y después de una espera larga | detectar que la UI cambió o se quedó colgada |
| Al final | evidencia del resultado |

Nunca en bucle cerrado: cada captura cuesta una transferencia. Si se necesita esperar, se espera una condición (sección 5) y se captura al final.

### 2.4 Qué revisar en una captura

- ¿El **foco** es la app/terminal correcta?
- ¿El texto está **completo** o cortado por los bordes?
- ¿Aparece un **diálogo** o teclado que tape lo importante?
- ¿Hay **mensaje de error** en rojo o una barra de progreso detenida?
- ¿La pantalla está **encendida y desbloqueada**?
- ¿La orientación coincide con la esperada (vertical/horizontal)?

### 2.5 Límites

- **`FLAG_SECURE`**: apps bancarias, DRM, gestores de contraseñas y algunas de mensajería devuelven una imagen **negra** aunque la pantalla se vea normal. No es un fallo de la captura; es una protección del sistema. No hay bypass sin root y no se debe intentar.
- **Video protegido** (Netflix, DRM): mismo caso.
- **Animaciones**: una captura a mitad de transición puede mostrar contenido desordenado. Esperar 300-500 ms tras una acción antes de capturar.
- **Pantalla apagada**: `screencap` puede devolver negro sin error. Comprobar `dumpsys power | grep mWakefulness`.

---

## 3. Interactuar

### 3.1 El foco lo decide todo

`input text` escribe en la **ventana con foco**, no en un proceso. Si el foco está en la app equivocada —o en la TUI del propio agente— el texto acaba ahí.

```bash
adb shell dumpsys window | grep -m1 mCurrentFocus
# mCurrentFocus=Window{6e8c347 u0 com.termux/com.termux.app.TermuxActivity}
```

Regla: **verificar el foco antes de escribir**, y abortar si no coincide con lo esperado. `scripts/adb-input.sh --expect-focus com.termux` lo hace por ti.

Caso típico de error: el agente corre dentro de una TUI en Termux y escribe comandos que esperaba enviar a una shell; el texto aparece en su propia caja de prompt.

### 3.2 Texto

```bash
adb shell input text "echo%shello"
```

- Los **espacios se escriben como `%s`**. Un espacio literal corta el argumento.
- Sin comillas internas (`"`), sin `<`, `>` ni `|`.
- **Solo ASCII**: acentos, `ñ` y emoji se pierden o rompen el comando. Para texto con acentos, usar el portapapeles del dispositivo (`termux-clipboard-set` vía `termux-api`) o una app que lo reciba.
- Para borrar: `input keyevent 67` (Retroceso) repetido, o `KEYCODE_MOVE_END` + `KEYCODE_DEL`.

### 3.3 Teclas

```bash
adb shell input keyevent 66     # Enter
```

| Código | Tecla | Código | Tecla |
|---|---|---|---|
| 66 | Enter | 4 | Atrás |
| 67 | Retroceso | 3 | Home |
| 61 | Tab | 26 | Encender/apagar pantalla |
| 122 | Ir al inicio | 123 | Ir al final |
| 19/20/21/22 | Arriba/Abajo/Izq/Der | 24/25 | Subir/bajar volumen |

Varias teclas en una sola llamada: `input keyevent 66 66 66`.

### 3.4 Toques y gestos

```bash
adb shell wm size                                   # resolución real, p. ej. 1080x2408
adb shell input tap 540 1200                        # centro de la pantalla
adb shell input swipe 540 1800 540 600 300          # desplazar hacia arriba en 300 ms
adb shell input swipe 540 1800 540 400 1000         # scroll lento
```

Limitaciones reales:

- Las coordenadas dependen de **resolución y densidad**. Lo que funciona en un equipo falla en otro. Nunca hardcodear: leer `wm size` y calcular proporciones.
- Los **gestos por coordenadas se rompen** con cambios de layout, barras de navegación distintas o teclado abierto.
- Preferir siempre una vía semántica antes que un tap (siguiente apartado).

### 3.5 Alternativas a `input`

| Necesidad | Comando |
|---|---|
| Abrir una app o una URL | `am start -a android.intent.action.VIEW -d "https://…"` |
| Ver la actividad en primer plano | `dumpsys activity activities \| grep -m1 topResumedActivity` |
| Leer el árbol de vistas con textos y límites | `uiautomator dump /sdcard/ui.xml && adb pull /sdcard/ui.xml` |
| Saber qué paquetes hay | `pm list packages` |
| Estado de batería, red, pantalla | `dumpsys battery`, `dumpsys connectivity`, `dumpsys power` |

**`uiautomator dump` es la vía robusta para tocar apps.** Genera un XML con cada nodo, su `text`, `resource-id` y `bounds`. Con eso se localiza el botón por texto y se pulsa su centro, sin adivinar coordenadas:

```bash
adb shell uiautomator dump /sdcard/ui.xml >/dev/null
adb pull /sdcard/ui.xml >/dev/null
grep -o 'text="[^"]*"[^>]*bounds="[^"]*"' ui.xml | head
```

Además sirve como alternativa **sin visión**: un agente que no pueda leer imágenes puede operar solo con el XML.

### 3.6 Esperar tras actuar

Tras un tap o un Enter, la UI tarda en reaccionar. Esperar 300-800 ms antes de capturar. Si la acción dispara una carga, esperar una condición real (sección 5), no un `sleep` adivinado.

---

## 4. Grabar la pantalla

### 4.1 `screenrecord`

```bash
adb shell screenrecord --bit-rate 8000000 --time-limit 170 /sdcard/demo.mp4 &
sleep 2
# ... acciones ...
adb shell pkill -INT screenrecord      # cierra el MP4 correctamente
wait
adb pull /sdcard/demo.mp4
```

- **Tope duro: 180 s.** `--time-limit` acepta hasta 180; usar 170 deja margen. Una grabación más larga se corta sola y el archivo queda truncado.
- `pkill -INT` (no `-9`) permite que el contenedor se cierre bien. Con `-9` el MP4 queda sin índice y no se reproduce.
- El archivo en `/sdcard` pertenece a `media_rw`; se copia con `adb pull`, no se edita desde Termux.
- El bitrate por defecto (4 Mbit/s) es bajo para texto. 8 Mbit/s es un buen punto para demos; 12 Mbit/s para pantallas con mucho movimiento.
- `screenrecord` **no graba audio** del dispositivo.

Ver el video resultante:

```bash
ffprobe -v error -show_entries stream=width,height,r_frame_rate -show_entries format=duration -of default=nw=1 demo.mp4
```

### 4.2 El problema de la rotación

`screenrecord` captura el **buffer del display**, no la composición ya rotada. Si el equipo está en horizontal, el archivo sale `2408x1080` aunque el usuario vea la pantalla en vertical. Al recortar ese video a 9:16 el texto queda ampliado y cortado por los lados, y el material es inservible.

Comprobación obligatoria **antes** de grabar:

```bash
adb shell dumpsys display | grep -m1 -oE "mCurrentOrientation=[0-9]+"
# mCurrentOrientation=0  → vertical (0), horizontal (1/3)
```

Forzar vertical:

```bash
adb shell settings put system accelerometer_rotation 0
adb shell settings put system user_rotation 0
```

Restaurar el giro automático después (si se había desactivado):

```bash
adb shell settings put system accelerometer_rotation 1
```

Comprobación **después** de grabar:

```bash
ffprobe -v error -select_streams v:0 -show_entries stream=width,height -of csv=p=0 demo.mp4
# 1080,2408  → correcto
# 2408,1080  → se grabó en horizontal: repetir
```

`scripts/adb-record.sh --portrait` hace las dos comprobaciones y avisa si el resultado sale apaisado.

### 4.3 Verificación por fotogramas

Un video se revisa mirando fotogramas concretos, no reproduciéndolo:

```bash
bash ~/.agents/skills/termux-oracle/scripts/adb-look.sh --video demo.mp4 --times 2,6,10,15
```

Genera una tira (contact sheet) con esos instantes. Qué comprobar:

- el texto está completo y legible,
- la acción clave aparece (comando escrito, botón pulsado, diálogo),
- el resultado final está en pantalla y no se pierde en el último frame,
- no hay pantalla negra ni transición a medias.

### 4.4 Eventos más largos que 180 s

Si lo que se quiere mostrar tarda más que el tope, se graba en **dos fases** y se unen:

```bash
# fase A: el inicio del evento
adb shell screenrecord --bit-rate 8000000 --time-limit 60 /sdcard/a.mp4 &
sleep 1
# ... se dispara la accion ...
sleep 12
adb shell pkill -INT screenrecord; wait

# ... se espera a que el evento termine (seccion 5) ...

# fase B: el desenlace
adb shell screenrecord --bit-rate 8000000 --time-limit 60 /sdcard/b.mp4 &
sleep 1
# ... comando o accion final ...
sleep 10
adb shell pkill -INT screenrecord; wait

adb pull /sdcard/a.mp4; adb pull /sdcard/b.mp4
printf "file 'a.mp4'\nfile 'b.mp4'\n" > partes.txt
ffmpeg -y -v error -f concat -safe 0 -i partes.txt -c copy demo.mp4
```

Si `-c copy` falla (parámetros distintos entre tomas), recodificar:

```bash
ffmpeg -y -v error -f concat -safe 0 -i partes.txt -c:v libx264 -preset veryfast -crf 18 -r 30 -an demo.mp4
```

El corte entre ambas fases se lee como un salto natural en un video técnico. Lo que no se debe hacer es grabar 170 s de una instalación y dejar el desenlace fuera.

---

## 5. Sincronizar sin OCR

Esperar píxeles es frágil. Es mejor esperar una **condición del sistema**.

| Situación | Condición a esperar |
|---|---|
| Terminó un `apt`/`dpkg` | el lock de dpkg queda libre (abajo) |
| Terminó un proceso | `pgrep -f "patrón"` sin resultados |
| Cargó una app | `dumpsys activity activities \| grep topResumedActivity` |
| Hay un diálogo | `uiautomator dump` y buscar el texto del botón |
| La pantalla se apagó | `dumpsys power \| grep mWakefulness` |

### Lock de dpkg

```bash
dpkg_busy() { ls -l /proc/[0-9]*/fd/ 2>/dev/null | grep -q "dpkg/lock"; }
while dpkg_busy; do sleep 2; done
```

Se lee `/proc/<pid>/fd` de los procesos del mismo uid, que es justo donde corre `dpkg`. Es exacto y no depende de la pantalla.

### La trampa de `pgrep -f`

```bash
# MAL: el patrón aparece en la propia linea de comandos del shell que lo ejecuta
while pgrep -f "mi_proceso" >/dev/null; do sleep 2; done
```

`pgrep -f` compara contra `/proc/<pid>/cmdline` **de todos los procesos**, incluido el shell que lanzó el bucle, cuya línea de comandos contiene el patrón. El bucle nunca termina. Salidas:

- `pgrep -f "[a]pt install"` (el corchete rompe la coincidencia consigo mismo), o
- esperar una condición de estado (lock, archivo, actividad) en lugar de un nombre de proceso.

El mismo cuidado aplica a `pkill -f "mi_script"` dentro de un script llamado `mi_script`: se mata a sí mismo.

### `sleep` donde sí tiene sentido

Solo para dar tiempo a que la UI pinte: 300-800 ms tras un tap, 1-2 s tras un `am start`. Nunca para esperar una descarga o una compilación.

---

## 6. Bucle de trabajo recomendado

```
1. adb-look.sh --check          → ¿conectado? ¿foco? ¿orientación? ¿pantalla encendida?
2. adb-look.sh                  → ver el estado inicial
3. decidir la acción
4. adb-input.sh --expect-focus X --text/--key/--tap ...
5. esperar la condición real (sección 5)
6. adb-look.sh                  → verificar el resultado
7. si algo falló, volver al paso 2 con el nuevo estado
```

Antes de una grabación, el paso 1 incluye forzar vertical si el material va a ser vertical. Después, verificar el MP4 con `ffprobe` y con fotogramas.

---

## 7. Trampas conocidas

| Síntoma | Causa | Solución |
|---|---|---|
| `adb devices` vacío | servicio de depuración reiniciado | `adb connect IP:PUERTO` nuevo |
| `more than one device` | entrada `offline` vieja | `adb disconnect IP:PUERTO` |
| `input text` no escribe nada | la ventana con foco no es la esperada | `dumpsys window \| grep mCurrentFocus` |
| Se escribe en la TUI del agente | el agente está en primer plano | cambiar de sesión/ventana antes de escribir |
| Captura negra | `FLAG_SECURE` o pantalla apagada | no hay bypass; desbloquear o usar otra app |
| Video 2408×1080 | equipo en horizontal | forzar `user_rotation=0` y repetir |
| MP4 no reproduce | `pkill -9` en vez de `-INT` | cortar con `pkill -INT screenrecord` |
| Video cortado a los 170 s | tope de `screenrecord` | grabar en dos fases (4.4) |
| `find /sdcard` no devuelve nada | `/sdcard` es symlink; `find` no lo sigue | usar ruta explícita o `find -L` |
| `/tmp` no existe | Termux no lo crea | usar `$TMPDIR` o `~/.cache` |
| Render/export reutiliza material viejo | caché por nombre y duración | incluir `mtime` + tamaño del origen en la clave de caché |

---

## 8. Privacidad y consentimiento

- Grabar o capturar **solo el propio dispositivo**, o uno para el que se tenga autorización explícita.
- Las capturas incluyen notificaciones, mensajes, correos y tokens visibles. Son datos sensibles: guardarlas en un directorio temporal, no compartirlas y **borrarlas al terminar**.
- Avisar al usuario antes de una grabación larga: la pantalla queda ocupada y el equipo puede calentarse.
- No intentar saltar `FLAG_SECURE` ni capturar apps protegidas.

```bash
rm -f ~/.cache/adb-look/*.png ~/.cache/adb-look/*.jpg 2>/dev/null
adb shell rm -f /sdcard/demo.mp4 /sdcard/.captura.png
```

---

## 9. Scripts incluidos

Están pensados para invocarse desde un agente; imprimen rutas y diagnósticos en texto plano.

```bash
S=~/.agents/skills/termux-oracle/scripts

# ver
bash $S/adb-look.sh --check                 # conexion, foco, orientacion, pantalla
bash $S/adb-look.sh                         # captura reducida -> imprime la ruta
bash $S/adb-look.sh --width 640 --out-dir ~/capturas
bash $S/adb-look.sh --video demo.mp4 --times 2,6,10,15

# interactuar
bash $S/adb-input.sh --expect-focus com.termux --text "echo%shello" --enter
bash $S/adb-input.sh --expect-focus com.termux --key 66
bash $S/adb-input.sh --tap 540,1200
bash $S/adb-input.sh --swipe 540,1800,540,600,300

# grabar
bash $S/adb-record.sh --out /sdcard/demo.mp4 --portrait
bash $S/adb-record.sh --stop
bash $S/adb-record.sh --check
```

Todos aceptan `ANDROID_SERIAL` para elegir dispositivo.

---

## 10. Sin i-HakLab / otros agentes

- Nada de este documento depende de i-HakLab: solo de `android-tools` y `ffmpeg`.
- Si el agente **no puede leer imágenes**, usar `uiautomator dump` + `dumpsys` como canal de texto (sección 3.5), y guardar las capturas para que las revise el humano.
- Si el agente corre **dentro** del dispositivo que quiere controlar, `input text` irá a su propia ventana si está en primer plano. Hay que dejar otra ventana/sesión visible antes de escribir.
- Permisos: si el agente restringe comandos, necesita `adb` y `ffmpeg` además de lectura de esta skill.

Para la guía de conexión paso a paso: `docs/android/adb.md` y `docs/android/wireless-debugging.md`.
