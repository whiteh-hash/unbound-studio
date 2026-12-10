#!/usr/bin/env bash
# Monta la herramienta de verificación (Godot, JDK, Gradle, SDK de Android) dentro del proyecto.
# Todo queda bajo /home/z/my-project/.toolchain para no escribir fuera del área de trabajo.
set -euo pipefail

BASE=/home/z/my-project/.toolchain
DL="$BASE/descargas"
LOG="$BASE/setup.log"
mkdir -p "$DL"

log() { echo "[$(date +%H:%M:%S)] $*" | tee -a "$LOG"; }

descargar() { # url destino
  local url="$1" destino="$2"
  log "Descargando $(basename "$destino")"
  curl -L -sS -m 1800 --retry 3 -C - -o "$destino" "$url"
}

# 1. Godot 4.8 estable (binario oficial, suma SHA-512 verificada)
if [ ! -x "$BASE/godot/godot" ]; then
  descargar "https://github.com/godotengine/godot/releases/download/4.8-stable/Godot_v4.8-stable_linux.x86_64.zip" "$DL/godot.zip"
  descargar "https://github.com/godotengine/godot/releases/download/4.8-stable/SHA512-SUMS.txt" "$DL/SHA512-SUMS.txt"
  esperado=$(grep "Godot_v4.8-stable_linux.x86_64.zip" "$DL/SHA512-SUMS.txt" | awk '{print tolower($1)}')
  real=$(sha512sum "$DL/godot.zip" | awk '{print $1}')
  if [ -z "$esperado" ] || [ "$esperado" != "$real" ]; then
    log "ERROR: la suma SHA-512 de Godot no coincide (esperado=$esperado real=$real)"
    exit 1
  fi
  log "Godot: SHA-512 correcto"
  mkdir -p "$BASE/godot"
  unzip -q -o "$DL/godot.zip" -d "$BASE/godot"
  chmod +x "$BASE"/godot/Godot_v4.8-stable_linux.x86_64
  mv "$BASE"/godot/Godot_v4.8-stable_linux.x86_64 "$BASE/godot/godot"
  log "Godot: $("$BASE/godot/godot" --version 2>/dev/null | tail -1)"
fi

# 2. JDK 17 (Temurin)
if [ ! -x "$BASE/jdk/bin/javac" ]; then
  descargar "https://api.adoptium.net/v3/binary/latest/17/ga/linux/x64/jdk/hotspot/normal/eclipse" "$DL/jdk.tar.gz"
  mkdir -p "$BASE/jdk"
  tar -xzf "$DL/jdk.tar.gz" -C "$BASE/jdk" --strip-components=1
  log "JDK: $("$BASE/jdk/bin/javac" -version 2>&1)"
fi

# 3. Gradle
if [ ! -x "$BASE/gradle/bin/gradle" ]; then
  descargar "https://services.gradle.org/distributions/gradle-8.14.3-bin.zip" "$DL/gradle.zip"
  unzip -q -o "$DL/gradle.zip" -d "$BASE"
  mv "$BASE/gradle-8.14.3" "$BASE/gradle"
  log "Gradle: $("$BASE/gradle/bin/gradle" --version 2>/dev/null | grep -m1 Gradle)"
fi

# 4. SDK de Android (línea de comandos)
if [ ! -x "$BASE/android-sdk/cmdline-tools/latest/bin/sdkmanager" ]; then
  descargar "https://dl.google.com/android/repository/commandlinetools-linux-11076708_latest.zip" "$DL/cmdline-tools.zip"
  mkdir -p "$BASE/android-sdk/cmdline-tools"
  unzip -q -o "$DL/cmdline-tools.zip" -d "$BASE/android-sdk/cmdline-tools"
  mv "$BASE/android-sdk/cmdline-tools/cmdline-tools" "$BASE/android-sdk/cmdline-tools/latest"
fi
export JAVA_HOME="$BASE/jdk"
export ANDROID_HOME="$BASE/android-sdk"
export ANDROID_SDK_ROOT="$BASE/android-sdk"
SDKM="$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager"
if [ ! -d "$ANDROID_HOME/platforms/android-35" ]; then
  log "Aceptando licencias del SDK"
  yes | "$SDKM" --licenses >/dev/null 2>&1 || true
  log "Instalando platform-tools, platforms;android-35, build-tools;35.0.0"
  "$SDKM" "platform-tools" "platforms;android-35" "build-tools;35.0.0" >>"$LOG" 2>&1
fi
log "SDK: $("$SDKM" --list_installed 2>/dev/null | tail -n +3 | head -10)"

log "HERRAMIENTA LISTA"
