#!/usr/bin/env bash
# Installiert InfluxDB 2 (OSS) auf dem "RasPi Helper" und richtet Org, Bucket und Admin-Benutzer ein.
# Aufruf auf dem Pi:  bash install_influxdb.sh
# Quelle der Schritte: https://docs.influxdata.com/influxdb/v2/install/
set -euo pipefail

ORG="${INFLUX_ORG:-masterarbeit}"
BUCKET="${INFLUX_BUCKET:-homeassistant}"
ADMIN_USER="${INFLUX_USER:-admin}"
RETENTION="${INFLUX_RETENTION:-0}"   # 0 = Daten nie löschen

# 1) InfluxDB 2 gibt es für ARM nur als 64-Bit (arm64). Auf 32-Bit-Raspberry-Pi-OS abbrechen.
ARCH="$(dpkg --print-architecture)"
if [ "$ARCH" != "arm64" ] && [ "$ARCH" != "amd64" ]; then
  echo "Fehler: Architektur '$ARCH'. InfluxDB 2 braucht ein 64-Bit-OS (arm64)." >&2
  echo "Bitte Raspberry Pi OS (64-bit) installieren." >&2
  exit 1
fi

# 2) Paketquelle von InfluxData hinzufügen (Schlüssel wird per Fingerprint geprüft)
sudo apt-get update
sudo apt-get install -y curl gpg
sudo install -d -m 0755 /etc/apt/keyrings
TMP="$(mktemp -d)"
curl --silent --location -o "$TMP/influxdata-archive.key" https://repos.influxdata.com/influxdata-archive.key
gpg --show-keys --with-fingerprint --with-colons "$TMP/influxdata-archive.key" 2>&1 \
  | grep -q '^fpr::*24C975CBA61A024EE1B631787C3D57159FC2F927:$' \
  || { echo "Fehler: Fingerprint des InfluxData-Schlüssels stimmt nicht." >&2; exit 1; }
gpg --dearmor < "$TMP/influxdata-archive.key" | sudo tee /etc/apt/keyrings/influxdata-archive.gpg > /dev/null
echo 'deb [signed-by=/etc/apt/keyrings/influxdata-archive.gpg] https://repos.influxdata.com/debian stable main' \
  | sudo tee /etc/apt/sources.list.d/influxdata.list > /dev/null
rm -rf "$TMP"

# 3) Server (influxdb2) und Kommandozeile (influxdb2-cli) installieren und starten
sudo apt-get update
sudo apt-get install -y influxdb2 influxdb2-cli
sudo systemctl enable --now influxdb

echo "Warte auf InfluxDB ..."
for _ in $(seq 1 30); do
  curl -sf http://localhost:8086/health > /dev/null && break
  sleep 1
done
curl -sf http://localhost:8086/health > /dev/null || { echo "InfluxDB antwortet nicht auf Port 8086." >&2; exit 1; }

# 4) Ersteinrichtung, nur wenn noch nicht geschehen. Das Passwort wird abgefragt und nicht gespeichert.
if curl -sf http://localhost:8086/api/v2/setup | grep -q '"allowed": *true'; then
  read -r -s -p "Neues Passwort für InfluxDB-Benutzer '$ADMIN_USER' (min. 8 Zeichen): " PW; echo
  influx setup --force \
    --org "$ORG" --bucket "$BUCKET" --username "$ADMIN_USER" --password "$PW" \
    --retention "$RETENTION"
  unset PW
else
  echo "InfluxDB ist schon eingerichtet, 'influx setup' wird übersprungen."
fi

echo
echo "Fertig. Weboberfläche: http://$(hostname -I | awk '{print $1}'):8086"
echo "Org: $ORG   Bucket: $BUCKET   Benutzer: $ADMIN_USER"
