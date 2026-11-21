#!/usr/bin/env bash
# adb-input.sh — interactuar con la pantalla de un Android desde Termux.
#
#   adb-input.sh --expect-focus com.termux --text "echo%shello" --enter
#   adb-input.sh --expect-focus com.termux --key 66
#   adb-input.sh --keys 66,66,66
#   adb-input.sh --tap 540,1200
#   adb-input.sh --swipe 540,1800,540,600,300
#
# Verifica el FOCO antes de escribir: si no coincide con --expect-focus no envia nada.
# Codigos de salida: 0 ok, 2 uso, 3 foco distinto, 4 dispositivo/tiempo agotado.
set -uo pipefail

TEXT=""
KEYS=""
TAP=""
SWIPE=""
EXPECT=""
ENTER=0
DELAY="0.3"
DEVICE="${ANDROID_SERIAL:-}"

usage() { sed -n '2,14p' "$0"; }
die() { local _m="$1" _c="${2:-2}"; echo "[!] $_m" >&2; exit "$_c"; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --text)         TEXT="${2:-}"; shift 2 ;;
    --key)          KEYS="${2:-}"; shift 2 ;;
    --keys)         KEYS="${2:-}"; shift 2 ;;
    --tap)          TAP="${2:-}"; shift 2 ;;
    --swipe)        SWIPE="${2:-}"; shift 2 ;;
    --expect-focus) EXPECT="${2:-}"; shift 2 ;;
    --enter)        ENTER=1; shift ;;
    --delay)        DELAY="${2:-}"; shift 2 ;;
    --device)       DEVICE="${2:-}"; shift 2 ;;
    -h|--help)      usage; exit 0 ;;
    *) echo "[!] opcion desconocida: $1" >&2; exit 2 ;;
  esac
done

[[ -n "$TEXT$KEYS$TAP$SWIPE" ]] || die "nada que hacer: usa --text, --keys, --tap o --swipe"

command -v adb >/dev/null 2>&1 || die "falta adb: pkg install android-tools"
[[ -z "$KEYS" || -z "$TAP$SWIPE$TEXT" ]] || die "combina --keys con una sola accion (text/tap/swipe)"
[[ -z "$TAP" || -z "$SWIPE" ]] || die "usa --tap o --swipe, no ambos"

adbs() { timeout 15 adb ${DEVICE:+-s "$DEVICE"} "$@" || { [[ $? -eq 124 ]] && die "adb agoto el tiempo (15 s)" 4; return 1; }; }

# --- foco --------------------------------------------------------------------
FOCUS=$(adbs shell dumpsys window 2>/dev/null | grep -m1 -oE 'mCurrentFocus=Window\{[^}]+\}')
[[ -n "$FOCUS" ]] || die "no pude leer el foco de la ventana" 4
echo "[i] foco actual: $FOCUS" >&2

if [[ -n "$EXPECT" ]]; then
  case "$FOCUS" in
    *"$EXPECT"*) : ;;
    *) die "el foco no contiene '$EXPECT': no se envia nada" 3 ;;
  esac
else
  echo "[i] sin --expect-focus: se escribe en la ventana que tenga el foco" >&2
fi

# --- validaciones -------------------------------------------------------------
if [[ -n "$TEXT" ]]; then
  if printf '%s' "$TEXT" | LC_ALL=C grep -q '[^ -~]'; then
    die "el texto tiene caracteres no ASCII (acentos, ñ, emoji): input text los pierde. Usa ASCII o el portapapeles del dispositivo"
  fi
  case "$TEXT" in
    *'"'*|*'<'*|*'>'*|*'|'*|*'&'*) die "el texto tiene caracteres que input text no maneja: \" < > | &" ;;
  esac
fi

if [[ -n "$KEYS" ]]; then
  [[ "$KEYS" =~ ^[0-9]+(,[0-9]+)*$ ]] || die "--keys debe ser numeros separados por comas (66,66,66)"
fi

if [[ -n "$TAP" ]]; then
  [[ "$TAP" =~ ^[0-9]+,[0-9]+$ ]] || die "--tap usa X,Y en pixeles (540,1200)"
fi

if [[ -n "$SWIPE" ]]; then
  [[ "$SWIPE" =~ ^[0-9]+,[0-9]+,[0-9]+,[0-9]+(,[0-9]+)?$ ]] || die "--swipe usa X1,Y1,X2,Y2[,ms] (540,1800,540,600,300)"
fi

# --- acciones ----------------------------------------------------------------
if [[ -n "$TEXT" ]]; then
  ESCAPED="${TEXT// /%s}"
  adbs shell input text "$ESCAPED" || die "fallo input text" 4
  echo "[ok] texto enviado: $TEXT" >&2
fi

if [[ -n "$KEYS" ]]; then
  IFS=',' read -r -a LIST <<< "$KEYS"
  for k in "${LIST[@]}"; do
    adbs shell input keyevent "$k" || die "fallo keyevent $k" 4
  done
  echo "[ok] teclas enviadas: $KEYS" >&2
fi

if [[ "$ENTER" -eq 1 ]]; then
  adbs shell input keyevent 66 || die "fallo Enter" 4
  echo "[ok] Enter" >&2
fi

if [[ -n "$TAP" ]]; then
  adbs shell input tap "${TAP%,*}" "${TAP#*,}" || die "fallo tap" 4
  echo "[ok] tap en $TAP" >&2
fi

if [[ -n "$SWIPE" ]]; then
  IFS=',' read -r X1 Y1 X2 Y2 MS <<< "$SWIPE"
  if [[ -n "${MS:-}" ]]; then
    adbs shell input swipe "$X1" "$Y1" "$X2" "$Y2" "$MS" || die "fallo swipe" 4
  else
    adbs shell input swipe "$X1" "$Y1" "$X2" "$Y2" || die "fallo swipe" 4
  fi
  echo "[ok] swipe $SWIPE" >&2
fi

sleep "$DELAY" 2>/dev/null || true
exit 0
