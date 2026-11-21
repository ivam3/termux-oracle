#!/usr/bin/env bash
# adb-look.sh — "ver" la pantalla de un Android desde Termux, para agentes de IA.
#
#   adb-look.sh --check                      estado de conexion, foco, orientacion, pantalla
#   adb-look.sh                             captura reducida (imprime la ruta del JPG)
#   adb-look.sh --width 640 --out-dir DIR   otra resolucion / otro destino
#   adb-look.sh --video rec.mp4 --times 2,6,10,15
#                                            tira de fotogramas de un video
#
# Variables: ANDROID_SERIAL (dispositivo), ADB_LOOK_DIR (destino por defecto)
set -uo pipefail

WIDTH=420
COLS=4
TIMES=""
VIDEO=""
CHECK=0
OUTDIR="${ADB_LOOK_DIR:-${HOME}/.cache/adb-look}"
DEVICE="${ANDROID_SERIAL:-}"

usage() { sed -n '2,14p' "$0"; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --check)      CHECK=1; shift ;;
    --width)      WIDTH="${2:-}"; shift 2 ;;
    --video)      VIDEO="${2:-}"; shift 2 ;;
    --times)      TIMES="${2:-}"; shift 2 ;;
    --cols)       COLS="${2:-}"; shift 2 ;;
    --out-dir)    OUTDIR="${2:-}"; shift 2 ;;
    --device)     DEVICE="${2:-}"; shift 2 ;;
    -h|--help)    usage; exit 0 ;;
    *) echo "[!] opcion desconocida: $1" >&2; exit 2 ;;
  esac
done

adbs() { timeout 30 adb ${DEVICE:+-s "$DEVICE"} "$@"; }

die() { echo "[!] $*" >&2; exit 1; }

need_adb() {
  command -v adb >/dev/null 2>&1 || die "falta adb: pkg install android-tools"
  local n
  n=$(adb devices 2>/dev/null | awk 'NR>1 && $2=="device"' | wc -l)
  [[ "$n" -ge 1 ]] || die "no hay dispositivo adb: empareja y conecta (ver --help / docs/android/wireless-debugging.md)"
  if [[ "$n" -gt 1 && -z "$DEVICE" ]]; then
    echo "[!] hay $n dispositivos; fija uno con --device IP:PUERTO o ANDROID_SERIAL" >&2
    exit 1
  fi
}

mkdir -p "$OUTDIR" 2>/dev/null || die "no puedo crear el directorio $OUTDIR"

stamp() { date +%Y%m%d-%H%M%S; }

# ---------- --check -----------------------------------------------------------
run_check() {
  need_adb
  echo "== dispositivos =="
  adb devices
  echo "== foco =="
  adbs shell dumpsys window 2>/dev/null | grep -m1 -oE 'mCurrentFocus=Window\{[^}]+\}' || echo "(sin foco)"
  echo "== actividad en primer plano =="
  adbs shell dumpsys activity activities 2>/dev/null | grep -m1 -oE 'topResumedActivity=.*' || true
  echo "== orientacion =="
  adbs shell dumpsys display 2>/dev/null | grep -m1 -oE 'mCurrentOrientation=[0-9]+' || echo "(no disponible)"
  echo "== resolucion =="
  adbs shell wm size 2>/dev/null
  echo "== pantalla =="
  adbs shell dumpsys power 2>/dev/null | grep -m1 -oE 'mWakefulness=[A-Za-z]+' || echo "(no disponible)"
  echo "[i] orientacion 0 = vertical, 1/3 = horizontal"
  echo "[i] screenrecord graba el buffer del display: en horizontal el video sale apaisado"
}

# ---------- captura -----------------------------------------------------------
luma_of() {
  # brillo medio (0-255) de una imagen: 1x1 en gris = promedio
  local v
  v=$(ffmpeg -v error -i "$1" -vf "scale=1:1,format=gray" -f rawvideo - 2>/dev/null | od -An -tu1 2>/dev/null | tr -d ' \n')
  echo "${v:-0}"
}

take_shot() {
  need_adb
  local out png jpg y
  out="$OUTDIR"
  png="$out/pantalla-$(stamp).png"
  jpg="${png%.png}.jpg"

  adbs exec-out screencap -p > "$png" 2>/dev/null || true
  if [[ ! -s "$png" ]] || [[ "$(head -c 8 "$png" 2>/dev/null | od -An -tx1 | tr -d ' \n')" != "89504e470d0a1a0a" ]]; then
    # plan B: capturar en el dispositivo y traer el archivo
    rm -f "$png"
    adbs shell screencap -p /sdcard/.adb-look.png >/dev/null 2>&1
    adbs pull /sdcard/.adb-look.png "$png" >/dev/null 2>&1
    adbs shell rm -f /sdcard/.adb-look.png >/dev/null 2>&1
  fi
  [[ -s "$png" ]] || die "la captura fallo (revisa la conexion adb)"

  ffmpeg -y -v error -i "$png" -vf "scale=${WIDTH}:-1" "$jpg" 2>/dev/null || cp "$png" "$jpg"
  rm -f "$png"

  y=$(luma_of "$jpg")
  if [[ "$y" -lt 8 ]]; then
    echo "[!] la imagen es casi negra ($y/255): pantalla apagada o app con FLAG_SECURE" >&2
  fi
  echo "$jpg"
}

# ---------- tira de fotogramas ------------------------------------------------
make_sheet() {
  command -v ffmpeg >/dev/null 2>&1 || die "falta ffmpeg: pkg install ffmpeg"
  [[ -f "$VIDEO" ]] || die "no existe el video: $VIDEO"

  local times="${TIMES:-2,5,10}"
  local -a ts files
  IFS=',' read -r -a ts <<< "$times"
  [[ "${#ts[@]}" -ge 1 ]] || die "lista de tiempos vacia"

  local tmp="$OUTDIR/.frames-$$"
  mkdir -p "$tmp" || die "no puedo crear $tmp"

  local t i=0
  for t in "${ts[@]}"; do
    i=$((i+1))
    ffmpeg -y -v error -ss "$t" -i "$VIDEO" -frames:v 1 \
      -vf "scale=${WIDTH}:-1" "$tmp/f$(printf '%02d' "$i").jpg" 2>/dev/null || true
    [[ -s "$tmp/f$(printf '%02d' "$i").jpg" ]] && files+=("$tmp/f$(printf '%02d' "$i").jpg")
  done
  [[ "${#files[@]}" -ge 1 ]] || { rm -rf "$tmp"; die "no se pudo extraer ningun fotograma"; }

  local sheet="$OUTDIR/fotogramas-$(stamp).jpg"

  if [[ "${#files[@]}" -eq 1 ]]; then
    cp "${files[0]}" "$sheet"
  else
    # filas de COLS imagenes, luego apiladas en vertical
    local idx=0 n="${#files[@]}" k rowfile args
    local -a rowimgs
    while [[ "$idx" -lt "$n" ]]; do
      k=0; args=()
      rowfile="$tmp/row$(printf '%02d' "$idx").jpg"
      while [[ "$k" -lt "$COLS" && "$idx" -lt "$n" ]]; do
        args+=(-i "${files[$idx]}")
        idx=$((idx+1)); k=$((k+1))
      done
      if [[ "$k" -eq 1 ]]; then
        cp "${args[1]}" "$rowfile"
      else
        ffmpeg -y -v error "${args[@]}" -filter_complex "hstack=inputs=${k}" "$rowfile" 2>/dev/null \
          || cp "${args[1]}" "$rowfile"
      fi
      rowimgs+=("$rowfile")
    done

    if [[ "${#rowimgs[@]}" -eq 1 ]]; then
      cp "${rowimgs[0]}" "$sheet"
    else
      local rargs=() r
      for r in "${rowimgs[@]}"; do rargs+=(-i "$r"); done
      ffmpeg -y -v error "${rargs[@]}" -filter_complex "vstack=inputs=${#rowimgs[@]}" "$sheet" 2>/dev/null \
        || cp "${rowimgs[0]}" "$sheet"
    fi
  fi

  rm -rf "$tmp"
  echo "$sheet"
}

# ---------- main --------------------------------------------------------------
if [[ "$CHECK" -eq 1 ]]; then run_check; exit 0; fi

if [[ -n "$VIDEO" ]]; then
  sheet=$(make_sheet) || exit 1
  echo "[i] video: $VIDEO"
  echo "[i] orden de los fotogramas: ${TIMES:-2,5,10} s (izq→der, arriba→abajo)"
  echo "$sheet"
  exit 0
fi

shot=$(take_shot) || exit 1
echo "$shot"
