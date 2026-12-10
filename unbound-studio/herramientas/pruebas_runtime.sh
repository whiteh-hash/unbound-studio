#!/usr/bin/env bash
# Ejecuta la importación y las pruebas automáticas del runtime con el Godot real.
# Uso: scripts/pruebas_runtime.sh [ruta_al_informe_json]
set -u
RAIZ=/home/z/my-project
export XDG_DATA_HOME=$RAIZ/.toolchain/xdg/data
export XDG_CONFIG_HOME=$RAIZ/.toolchain/xdg/config
export XDG_CACHE_HOME=$RAIZ/.toolchain/xdg/cache
GODOT=$RAIZ/.toolchain/godot/godot
PROYECTO=$RAIZ/unbound-studio/runtime
cd "$PROYECTO" || exit 2
echo "== import =="
timeout 300 "$GODOT" --headless --path "$PROYECTO" --import 2>&1 | tail -n 40
echo "== pruebas =="
REGISTRO=${2:-/home/z/my-project/work/pruebas_godot.log}
timeout 900 "$GODOT" --headless --path "$PROYECTO" --fixed-fps 60 res://tests/pruebas.tscn > "$REGISTRO" 2>&1
CODIGO=$?
grep -v "^Godot Engine" "$REGISTRO" | tail -n 120
echo "== codigo: $CODIGO (registro completo: $REGISTRO) =="
if [ $# -ge 1 ]; then
  cp "$XDG_DATA_HOME/godot/app_userdata/Unbound Studio Runtime/informe_pruebas.json" "$1" 2>/dev/null \
    || find "$XDG_DATA_HOME" -name informe_pruebas.json -exec cp {} "$1" \;
fi
