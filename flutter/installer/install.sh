#!/bin/bash
# RoadBook Pi 2.0 - Instalación en la Raspberry Pi (flutter-pi)
#
# Uso (desde la carpeta descomprimida del paquete roadbook-pi-2.0-armv7):
#   ./install.sh [--datos CARPETA] [-y]
#
#   --datos CARPETA  Dónde viven config.json, database/ y resources/.
#                    Para seguir usando los datos de la 1.x, pasá la carpeta
#                    donde está instalada (ej: ~/roadbook_pi). Por defecto:
#                    ~/roadbook-pi
#   -y               No preguntar (acepta todos los cambios de sistema).
#
# Qué hace:
#   1. Instala las bibliotecas que necesita flutter-pi (gráficos, táctil,
#      audio, fuentes).
#   2. Habilita el driver gráfico KMS y el puerto serie del GPS (pines GPIO
#      14/15), y saca la consola de ese puerto.
#   3. Configura el arranque en modo consola: flutter-pi dibuja directo en
#      la pantalla y no puede convivir con el escritorio.
#   4. Crea el servicio systemd "roadbook-pi" para que arranque solo.
#
# Los cambios de los pasos 2 y 3 necesitan reiniciar la Pi.

set -e

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP="$DIR/app"
DATA="$HOME/roadbook-pi"
YES=0
while [ $# -gt 0 ]; do
    case "$1" in
        --datos) DATA="$(realpath -m "$2")"; shift 2 ;;
        -y) YES=1; shift ;;
        -h|--help) sed -n 2,22p "$0"; exit 0 ;;
        *) echo "Opción desconocida: $1"; exit 1 ;;
    esac
done

confirm() {
    [ "$YES" = 1 ] && return 0
    read -r -p "$1 [S/n] " r
    case "$r" in [nN]*) return 1 ;; *) return 0 ;; esac
}

echo "=== RoadBook Pi 2.0 - Instalación ==="
echo "Aplicación: $APP"
echo "Datos:      $DATA"

if [ ! -f "$APP/flutter_assets/kernel_blob.bin" ] && [ ! -f "$APP/app.so" ]; then
    echo "No se encontró la aplicación compilada en $APP"
    exit 1
fi
ARCH="$(uname -m)"
if [ "$ARCH" != "armv7l" ] && [ "$ARCH" != "armv6l" ]; then
    echo "Aviso: este paquete es para Raspberry Pi OS de 32 bits (armv7)."
    echo "       Esta Pi reporta $ARCH; puede no arrancar."
fi

echo ""
echo "--- 1. Bibliotecas de sistema ---"
sudo apt-get update
sudo apt-get install -y \
    libgl1-mesa-dri libgbm1 libegl1 libgles2 libdrm2 \
    libinput10 libxkbcommon0 libudev1 libsystemd0 \
    libsqlite3-0 fontconfig fonts-dejavu-core \
    gstreamer1.0-tools gstreamer1.0-plugins-base gstreamer1.0-plugins-good gstreamer1.0-alsa \
    alsa-utils gpsd gpsd-clients
sudo usermod -aG render,video,input,dialout,audio "$USER"

CONFIG=/boot/firmware/config.txt
[ -f "$CONFIG" ] || CONFIG=/boot/config.txt

echo ""
echo "--- 2. Pantalla (KMS) y puerto serie del GPS ---"
if confirm "¿Habilitar KMS y el UART del GPS en $CONFIG?"; then
    grep -q "^dtoverlay=vc4-kms-v3d" "$CONFIG" || echo "dtoverlay=vc4-kms-v3d" | sudo tee -a "$CONFIG" > /dev/null
    if command -v raspi-config > /dev/null; then
        sudo raspi-config nonint do_serial_cons 1   # sin consola en el puerto serie
        sudo raspi-config nonint do_serial_hw 0     # pero con el UART habilitado
    else
        grep -q "^enable_uart=1" "$CONFIG" || echo "enable_uart=1" | sudo tee -a "$CONFIG" > /dev/null
    fi
fi

echo ""
echo "--- 3. Arranque en modo consola ---"
if confirm "¿Arrancar en consola (sin escritorio)? flutter-pi lo necesita."; then
    if command -v raspi-config > /dev/null; then
        sudo raspi-config nonint do_boot_behaviour B2
    else
        sudo systemctl set-default multi-user.target
    fi
fi

echo ""
echo "--- 4. Datos y servicio ---"
mkdir -p "$DATA/database" "$DATA/logs" "$DATA/resources"
for c in images audio icons maps routes; do mkdir -p "$DATA/resources/$c"; done

FLUTTER_PI="$APP/flutter-pi"
[ -x "$FLUTTER_PI" ] || FLUTTER_PI="$(command -v flutter-pi || true)"
if [ -z "$FLUTTER_PI" ]; then
    echo "No se encontró el ejecutable flutter-pi (ni en el paquete ni en el sistema)."
    exit 1
fi

sed -e "s|__APP__|$APP|g" -e "s|__DATA__|$DATA|g" -e "s|__USER__|$USER|g" \
    -e "s|__FLUTTER_PI__|$FLUTTER_PI|g" "$DIR/roadbook-pi.service.template" \
    | sudo tee /etc/systemd/system/roadbook-pi.service > /dev/null
sudo systemctl daemon-reload
sudo systemctl enable roadbook-pi.service

cat <<FIN

=== Instalación completa ===

Reiniciá la Raspberry Pi para aplicar la pantalla, el puerto serie y el
arranque en consola:   sudo reboot

Después arranca sola. Comandos útiles:
  Ver estado:       systemctl status roadbook-pi
  Ver logs:         journalctl -u roadbook-pi -f
  Probar a mano:    sudo systemctl stop roadbook-pi
                    ROADBOOK_ROOT="$DATA" "$FLUTTER_PI" --release "$APP"
  Deshabilitar:     sudo systemctl disable --now roadbook-pi

Configuración: $DATA/config.json (o desde la pantalla Configuración).
Para el GPS por los pines GPIO usá el backend "Puerto serie" con /dev/serial0.
FIN
