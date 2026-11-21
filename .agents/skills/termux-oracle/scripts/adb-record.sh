#!/usr/bin/env bash
# adb-record.sh — grabar la pantalla de un Android desde Termux.
#
#   adb-record.sh --out /sdcard/demo.mp4 --portrait     empieza a grabar
#   adb-record.sh --stop                                corta, trae el MP4 y lo valida
#   adb-record.sh --check                               conexion, orientacion y foco
#
#   --max 170        tope de segundos (screenrecord no pasa de 180)
#   --bitrate 8M     4M por defecto es poco para texto; 8M-12M para demos
#   --portrait       fuerza vertical antes de grabar (el MP4 se valida al cortar)
#   --restore-rotation  devuelve accelerometer_rotation=1 al cortar
set -uo pipefail

OUT="/sdcard/adb-record-$(date +%Y%m%d-%H%M%S).mp4"
MAX=170
BITRATE="8M"
PORTRAIT=0
RESTORE=0
STOP=0
CHECK=0
DEVICE="${ANDROID_SERIAL:-}"
STATE="${ADB_RECORD_DIR:-${HOME}/.cache/adb-record}"

usage() { sed -n '2,14p' "$0"; }
die() { local _m="$1" _c="${2:-2}"; echo "[!] $_m" >&2; exit "$_c"; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --out)              OUT="${2:-}"; shift 2 ;;
    --max)              MAX="${2:-}"; shift 2 ;;
    --bitrate)          BITRATE="${2:-}"; shift 2 ;;
    --portrait)         PORTRAIT=1; shift ;;
    --restore-rotation) RESTORE=1; shift ;;
    --stop)             STOP=1; shift ;;
    --check)            CHECK=1; shift ;;
    --device)           DEVICE="${2:-}"; shift 2 ;;
    -h|--help)          usage; exit 0 ;;
    *) echo "[!] opcion desconocida: $1" >&2; exit 2 ;;
  esac
done

adbs() { timeout 15 adb ${DEVICE:+-s "$DEVICE"} "$@"; }

need_adb() {
  command -v adb >/dev/null 2>&1 || die "falta adb: pkg install android-tools"
  local n
  n=$(adb devices 2>/dev/null | awk 'NR>1 && $2=="device"' | wc -l)
  [[ "$n" -ge 1 ]] || die "no hay dispositivo adb (ver docs/android/wireless-debugging.md)" 4
  if [[ "$n" -gt 1 && -z "$DEVICE" ]]; then
    die "hay $n dispositivos; fija uno con --device o ANDROID_SERIAL" 4
  fi
}

normalize_bitrate() {
  case "$BITRATE" in
    *[Mm]) local n="${BITRATE%[Mm]}"; [[ "$n" =~ ^[0-9]+$ ]] || die "bitrate invalido: $BITRATE"; BR=$((n*1000000)) ;;
    *[Kk]) local n="${BITRATE%[Kk]}"; [[ "$n" =~ ^[0-9]+$ ]] || die "bitrate invalido: $BITRATE"; BR=$((n*1000)) ;;
    *)     [[ "$BITRATE" =~ ^[0-9]+$ ]] || die "bitrate invalido: $BITRATE"; BR="$BITRATE" ;;
  esac
}

mkdir -p "$STATE" 2>/dev/null || die "no puedo crear $STATE"

# ---------- --check -----------------------------------------------------------
if [[ "$CHECK" -eq 1 ]]; then
  need_adb
  echo "== dispositivos =="; adb devices
  echo "== foco =="; adbs shell dumpsys window 2>/dev/null | grep -m1 -oE 'mCurrentFocus=Window\{[^}]+\}' || echo "(sin foco)"
  echo "== orientacion =="; adbs shell dumpsys display 2>/dev/null | grep -m1 -oE 'mCurrentOrientation=[0-9]+' || echo "(no disponible)"
  echo "== resolucion =="; adbs shell wm size 2>/dev/null
  echo "== pantalla =="; adbs shell dumpsys power 2>/dev/null | grep -m1 -oE 'mWakefulness=[A-Za-z]+' || echo "(no disponible)"
  exit 0
fi

# ---------- --stop ------------------------------------------------------------
if [[ "$STOP" -eq 1 ]]; then
  need_adb
  local_pid=""
  remote="$OUT"
  if [[ -f "$STATE/state" ]]; then
    # shellcheck disable=SC1090
    remote=$(sed -n '1p' "$STATE/state")
    local_pid=$(sed -n '2p' "$STATE/state")
  fi

  adbs shell pkill -INT screenrecord >/dev/null 2>&1 || true
  [[ -n "$local_pid" ]] && kill "$local_pid" 2>/dev/null || true
  sleep 2

  base=$(basename "$remote")
  local_file="$STATE/$base"
  rm -f "$local_file"
  if ! timeout 300 adb ${DEVICE:+-s "$DEVICE"} pull "$remote" "$local_file" >/dev/null 2>&1 || [[ ! -s "$local_file" ]]; then
    die "no pude traer el video desde $remote" 4
  fi

  if command -v ffprobe >/dev/null 2>&1; then
    dims=$(ffprobe -v error -select_streams v:0 -show_entries stream=width,height -of csv=p=0 "$local_file" 2>/dev/null)
    dur=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$local_file" 2>/dev/null)
    echo "[i] ${dims}  ${dur}s"
    w="${dims%,*}"; h="${dims#*,}"
    if [[ -n "$w" && -n "$h" && "$w" -gt "$h" ]]; then
      echo "[!] el video salio APAISADO (${w}x${h}): el equipo estaba en horizontal al grabar" >&2
      rc=5
    else
      rc=0
    fi
  else
    echo "[i] instala ffmpeg para validar dimensiones y duracion"
    rc=0
  fi

  if [[ "$RESTORE" -eq 1 ]]; then
    adbs shell settings put system accelerometer_rotation 1 >/dev/null 2>&1 || true
    echo "[i] giro automatico restaurado"
  fi

  rm -f "$STATE/state"
  echo "$local_file"
  exit "${rc:-0}"
fi

# ---------- start -------------------------------------------------------------
need_adb
normalize_bitrate
[[ "$MAX" =~ ^[0-9]+$ ]] || die "max invalido: $MAX"
[[ "$MAX" -ge 1 && "$MAX" -le 180 ]] || die "max debe estar entre 1 y 180 (tope de screenrecord)"
[[ -n "$OUT" ]] || die "falta --out"

if [[ "$PORTRAIT" -eq 1 ]]; then
  adbs shell settings put system accelerometer_rotation 0 >/dev/null 2>&1 || true
  adbs shell settings put system user_rotation 0 >/dev/null 2>&1 || true
  sleep 1
fi

adbs shell rm -f "$OUT" >/dev/null 2>&1 || true

# ojo: sin timeout 15, la grabacion debe vivir en segundo plano
adb ${DEVICE:+-s "$DEVICE"} shell screenrecord --bit-rate "$BR" --time-limit "$MAX" "$OUT" >/dev/null 2>&1 &
PID=$!
printf '%s\n%s\n' "$OUT" "$PID" > "$STATE/state"

sleep 1
if ! kill -0 "$PID" 2>/dev/null; then
  rm -f "$STATE/state"
  die "screenrecord no arranco (revisa 'adb devices' y la ruta $OUT)" 4
fi

echo "[i] grabando hasta ${MAX}s en $OUT (${BR} bit/s)"
echo "[i] para cortar:  adb-record.sh --stop${DEVICE:+ --device $DEVICE}"
