# CLAUDE.md

Hinweise für Claude (und Menschen) zur Arbeit in diesem Repo. Bitte kurz halten und bei neuen Erkenntnissen aktualisieren.

## Kontext: Masterarbeit (Ostfalia, Smart Home Forensics)

Dieses Repo ist eine Kopie des Godot-Smart-Home-Demonstrators einer anderen Studiengruppe. Das Original liegt unverändert als eigenes Repo (Baseline). Deren ToDos (`0_docs/todos/`, `0_docs/ideas/`) sind **nicht** Ziel dieser Arbeit, nur Hintergrund.

Forschungsfragen:
1. Lassen sich aufgezeichnete Daten echter Smart-Home-Geräte (Home Assistant) in der grafischen Ansicht wiedergeben, um Forensik zu unterstützen?
2. Welche Sensorik und wie viele Sensoren braucht man mindestens, um die Position einer Person in der Wohnung aussagekräftig vorherzusagen?
3. Wie gut ist die Vorhersage bei mehreren Personen, bzw. wie viele Sensoren braucht man dann?

Geplante Schritte:
1. Eigene Wohnung in Sweet Home 3D nachbauen und ins Spiel einbinden.
2. Sensorik in der eigenen Wohnung simulieren (`sensor_sim`, `config/maps/…/sensors.json`).
3. Echte Home-Assistant-Daten wiedergeben (Replay).
4. Position schätzen und anzeigen (z. B. als Punktwolke).

## Arbeitsweise

- Der Autor ist neu bei Git und möchte Code-Änderungen möglichst **selbst** machen. Erkläre Änderungen und schlage sie vor, statt große Umbauten ungefragt umzusetzen. Kleine, nachvollziehbare Commits.
- Sprache: Deutsch.
- Nicht in `main` pushen; Änderungen über Branch + Pull Request.

## Architektur

```
Godot-Spiel (godot_game_sh3d_obj/, Godot 4.3)
   │ game/*  (Positionen, Tür-/Fensterzustände)  ▲ Befehle
   ▼                                             │
Mosquitto (MQTT, :1883) ◀── sensors/* ── sensor_sim (Python)
   │
   ▼
hub (Python) ──▶ TimescaleDB (:5432) ──▶ Grafana (:3000)
```

| Ordner | Inhalt |
|---|---|
| `godot_game_sh3d_obj/` | Spiel. Topics und Payloads im Kopf von `project/scripts/GameBridge.gd` |
| `sweet_home_3d/` | Wohnung als `home.sh3d` + OBJ-Export |
| `sensor_sim/` | Sensor-Simulator: `main.py` (Loop), `src/SimCore.py`, `src/sensors/` |
| `config/maps/default/sensors.json` | Sensor-Definitionen für `sensor_sim` |
| `hub/hub.py` | Schreibt MQTT-Verkehr in TimescaleDB (`timescaledb/init/001_schema.sql`) |
| `grafana_setup/` | Datasource und Dashboard |
| `docker-compose.yml` | Broker, DB, hub, sensor_sim, Grafana |

## Starten

```bash
docker compose up -d                          # Broker, DB, hub, sensor_sim, Grafana
docker compose logs -f sensor_sim             # Ausgabe des Simulators
docker exec shf_mqtt_broker mosquitto_sub -t '#' -v   # gesamten MQTT-Verkehr mitlesen
```

- `sensor_sim/` ist als Volume gemountet: nach Code-Änderungen reicht `docker compose restart sensor_sim`.
- Spiel: `make godot` (Editor) bzw. `make build-native`. Die Makefile lädt Godot für **Linux** herunter; auf dem Mac Godot 4.3 selbst installieren und `godot_game_sh3d_obj/project/project.godot` öffnen. Broker: `tcp://localhost:1883`.
- Wohnung ändern: in SH3D als OBJ nach `sweet_home_3d/` exportieren, dann `make prepare-obj` (siehe `godot_game_sh3d_obj/README.md`, `0_docs/howto_sweet_home_3d.md`).

## Aktueller Stand und bekannte Stolpersteine

**MQTT-Topics (vom Spiel, siehe `GameBridge.gd`):**
- `game/player_positions/pos`, Payload `{"time", "players":[{"id","x","z","moving"}]}`, retained, höchstens alle 0,2 s und nur bei Änderung.
- `game/doors_windows/state`, Payload `{"time", "openings":[{"id","name","kind","open"}]}`.

**sensor_sim (Stand dieses Repos, identisch mit der lokalen Kopie):**
- `main.py` nimmt das zweite Topic-Segment als Nachrichtentyp. `game/player_positions/pos` landet damit in `SimCore.handle_message("player_positions", …)` und wird korrekt ausgewertet (`x`, `z`). Das Feld `moving` wird ignoriert; Bewegung = Position hat sich seit dem letzten Tick geändert.
- Tick-Intervall: `TickHandler(interval_seconds=1)` in `main.py`. Pro Tick publiziert jeder Sensor auf `sensors/<typ>/<id>`, Payload `{"time","id","label","room","value":0|1}`.
- **Kontaktsensoren funktionieren mit dem Spiel derzeit nicht:** `SimCore` erwartet noch die alten Topics `game/door` / `game/window` mit `payload.device_id`. Das Spiel sendet aber `game/doors_windows/state` mit einer `openings`-Liste → Log zeigt „Unknown game message type: doors_windows“.
- Bewegungsmelder = Kreis (`radius` in m) um `map_position`, **ohne Wände**. Erkennt also durch Wände hindurch.
- `sensors.json` stammt von einer **alten Karte**: Positionen passen nicht zur aktuellen Wohnung (z. B. `hallway-pir-01` und `office-pir-01` liegen auf demselben Punkt). Für die eigene Wohnung neu setzen.

**Koordinaten SH3D → Spiel (Meter, für das aktuelle `home.sh3d`):**
```
x_spiel = (x_sh3d + 1104.65) / 100
z_spiel = (y_sh3d + 903.72)  / 100
```
SH3D rechnet in cm; das Spiel verschiebt das Haus so, dass seine minimale Ecke im Ursprung liegt. Nach dem Nachbau der eigenen Wohnung ändern sich die Offsets und müssen neu bestimmt werden (z. B. Spielposition einer Person mit ihrer Position im SH3D-Plan vergleichen).
