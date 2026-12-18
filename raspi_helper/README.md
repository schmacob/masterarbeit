# RasPi Helper: InfluxDB als externe Datenbank

Der Raspberry Pi „RasPi Helper“ sammelt dauerhaft die Daten der echten Smart-Home-Geräte
(Home Assistant), damit sie später im Spiel wiedergegeben (Replay) und für die Positionsschätzung
ausgewertet werden können.

## Warum InfluxDB 2?

- Das Dashboard des echten Labors (`grafana_setup/reference/SHF-SHoT-influxdb.json`) fragt
  InfluxDB 2 mit Flux ab (`from(bucket: …)`). Gleiche Version = Abfragen und Dashboard lassen sich
  übernehmen.
- Home Assistant hat eine fertige InfluxDB-Integration, die v2 unterstützt.
- InfluxDB 3 Core ist für lange Aufzeichnungen ungeeignet (siehe
  `0_docs/ideas/01_smart_sensors_real_and_simulated.md`).

## Voraussetzungen

- **Raspberry Pi OS 64-bit** (Bookworm oder neuer). Prüfen: `dpkg --print-architecture` muss
  `arm64` ausgeben. Auf 32-Bit (`armhf`) läuft InfluxDB 2 nicht.
- SSH-Zugang zum Pi und Internet auf dem Pi.
- Empfehlung: Daten auf SSD/USB-Stick statt SD-Karte, weil Dauer-Schreiben SD-Karten verschleißt.

## Installation

Vom Mac aus (im Repo-Ordner), `<pi>` durch Hostnamen oder IP des Pi ersetzen:

```bash
scp raspi_helper/install_influxdb.sh <benutzer>@<pi>:~
ssh <benutzer>@<pi>
bash install_influxdb.sh
```

Das Skript

1. prüft, ob das OS 64-bit ist,
2. fügt die offizielle Paketquelle von InfluxData hinzu (Schlüssel per Fingerprint geprüft),
3. installiert `influxdb2` und `influxdb2-cli` und startet den Dienst (Port 8086, startet beim Booten mit),
4. legt beim ersten Mal Organisation `masterarbeit`, Bucket `homeassistant` (Daten werden nie
   gelöscht) und Benutzer `admin` an. Das Passwort wird abgefragt.

Namen ändern: z. B. `INFLUX_BUCKET=wohnung bash install_influxdb.sh`.

## Prüfen

```bash
systemctl status influxdb          # muss "active (running)" zeigen
curl http://localhost:8086/health  # "status": "pass"
influx bucket list                 # Bucket "homeassistant" vorhanden
```

Weboberfläche im Browser: `http://<pi>:8086`, Anmeldung mit `admin` und dem gewählten Passwort.

## Token für Home Assistant (nächster Schritt)

Für Home Assistant einen eigenen Token anlegen, der nur in den Bucket schreiben darf
(nicht den Admin-Token verwenden):

```bash
BUCKET_ID=$(influx bucket list --name homeassistant --hide-headers | awk '{print $1}')
influx auth create --org masterarbeit --description "home-assistant" \
  --write-bucket "$BUCKET_ID" --read-bucket "$BUCKET_ID"
```

Der ausgegebene Token kommt in die InfluxDB-Integration von Home Assistant
(API-Version 2, Host `<pi>`, Port 8086, Organisation `masterarbeit`, Bucket `homeassistant`).
Den Token **nicht** ins Repo committen.
