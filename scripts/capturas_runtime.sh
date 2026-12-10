#!/usr/bin/env bash
# Capturas del juego de ejemplo con el renderizador real de Godot (Compatibility / GLES3)
# sobre un servidor X virtual y Mesa por software. No necesita GPU.
#
#   capturas_runtime.sh <carpeta_del_juego> <carpeta_de_salida> [horizontal|vertical]
#
# xvfb-run no sirve aquí porque exige xauth (no instalado): se arranca Xvfb a mano.
set -u
RAIZ=/home/z/my-project
GODOT="$RAIZ/.toolchain/godot/godot"
PROYECTO="$RAIZ/unbound-studio/runtime"
JUEGO="${1:-$RAIZ/unbound-studio/ejemplos/selva-salvaje}"
SALIDA="${2:-$RAIZ/work/capturas}"
ORIENTACION="${3:-horizontal}"
PANTALLA=":97"

export XDG_DATA_HOME="$RAIZ/.toolchain/xdg/data"
export XDG_CONFIG_HOME="$RAIZ/.toolchain/xdg/config"
export XDG_CACHE_HOME="$RAIZ/.toolchain/xdg/cache"
export LIBGL_ALWAYS_SOFTWARE=1
export GALLIUM_DRIVER=llvmpipe
export DISPLAY="$PANTALLA"

if [ "$ORIENTACION" = "vertical" ]; then
	TAMANO="412x915"
else
	TAMANO="915x412"
fi

Xvfb "$PANTALLA" -screen 0 1280x1024x24 -nolisten tcp > "$RAIZ/work/xvfb.log" 2>&1 &
XVFB_PID=$!
trap 'kill "$XVFB_PID" 2>/dev/null' EXIT
sleep 1

cd "$PROYECTO" || exit 2
# El índice de clases (class_name) se actualiza al importar; sin esto no encuentra UbCapture.
timeout 300 "$GODOT" --headless --path "$PROYECTO" --import > "$RAIZ/work/capturas_import.log" 2>&1
timeout 420 "$GODOT" --path "$PROYECTO" --rendering-driver opengl3 --resolution "$TAMANO" --audio-driver Dummy -- \
	--ub-proyecto "$JUEGO" --ub-capturas "$SALIDA" > "$RAIZ/work/capturas_godot.log" 2>&1
CODIGO=$?
echo "== codigo: $CODIGO (registro completo: $RAIZ/work/capturas_godot.log) =="
grep -a "UB_CAPTURAS" "$RAIZ/work/capturas_godot.log" | cut -c1-1500
ls -la "$SALIDA" 2>/dev/null
exit $CODIGO
