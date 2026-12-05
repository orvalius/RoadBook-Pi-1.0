# RoadBook Pi 2.0 — instalación en la Raspberry Pi

Paquete para **Raspberry Pi OS de 32 bits** (Pi 2 en adelante), generado por
GitHub Actions en cada cambio (artefacto `roadbook-pi-2.0-armv7`).

1. Descargá el artefacto desde la pestaña *Actions* del repositorio y copialo
   a la Pi (pendrive o `scp`).
2. Descomprimilo: `unzip roadbook-pi-2.0-armv7.zip -d roadbook-pi-2.0`
3. Instalá: `cd roadbook-pi-2.0 && ./install.sh`
   - Para reutilizar los datos de la 1.x (waypoints, mapas, config):
     `./install.sh --datos ~/roadbook_pi`
4. Reiniciá: `sudo reboot`

La 2.0 usa los mismos `config.json`, `database/roadbook.db` y `resources/` que
la 1.x, sin migraciones. La 1.x puede quedar instalada como respaldo (no
arrancan las dos a la vez: deshabilitá su servicio con
`./installer/disable_autostart.sh` de la 1.x).
