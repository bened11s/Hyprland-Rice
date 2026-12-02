#!/usr/bin/env python3
"""Akku von AirPods/Beats ueber Apples Zubehoer-Protokoll (AAP).

BlueZ liefert fuer AirPods keinen Akkustand – die Huellen und Hoerer sprechen
dafuer Apples eigenes Protokoll auf L2CAP-PSM 0x1001. Nach dem Handshake
schickt das Geraet einen Batteriestatus fuer linken Hoerer, rechten Hoerer und
das Case.

Aufruf (aus Power.qml):

    aap_battery.py "AA:BB:CC:DD:EE:FF|/org/bluez/hci0/dev_AA_BB_..." [...]
    aap_battery.py --follow "AA:BB:…|/org/bluez/…" [...]

Ohne --follow wird einmal gelesen und ein JSON-Objekt ausgegeben. Mit
--follow bleibt die AAP-Verbindung offen; jede Batteriemeldung kommt als
eigene JSON-Zeile, damit die Shell nicht pollen muss und Zustandswechsel
(Hoerer aus der Box, Case auf) sofort ankommen. Alle 10 s wird die
Benachrichtigung erneut angefordert, sonst meldet sich das Geraet nur etwa
einmal pro Minute.

Die AirPods erlauben nur eine AAP-Verbindung: waehrend die Shell laeuft,
also keinen zweiten --follow- oder Einmalaufruf starten (der bekommt keine
frischen Werte). Beim Start beendet --follow deshalb alte Instanzen.

Nur Geraete von Apple (Modalias-Hersteller 0x004C) bzw. mit AirPods-/Beats-
Namen werden angefasst. Ohne Apple-Geraet endet --follow mit Code 3.

Ein geschlossenes Case schlaeft und meldet "getrennt" ohne Wert. Damit die
Anzeige wie unter iOS den zuletzt bekannten Stand behaelt, merkt sich das
Skript die letzten Werte in ~/.local/state/dynamic-island/aap-battery.json.
"""
from __future__ import annotations

import json
import os
import re
import signal
import socket
import subprocess
import sys
import threading
import time

PSM = 0x1001
STATE = os.path.expanduser("~/.local/state/dynamic-island/aap-battery.json")

HANDSHAKE = bytes.fromhex("00000400010002000000000000000000")
FEATURES = bytes.fromhex("040004004d00d700000000000000")
NOTIFY = bytes.fromhex("040004000f00ffffffff")
BATTERY_HEADER = bytes.fromhex("040004000400")

# Komponenten im Batteriepaket
PARTS = {0x02: "right", 0x04: "left", 0x08: "case"}
# Status im Batteriepaket
CHARGING, DISCONNECTED = 0x01, 0x04

APPLE_NAMES = re.compile(r"airpods|beats|powerbeats|studio ?buds|solo ?buds", re.I)

STOP = threading.Event()
PRINT_LOCK = threading.Lock()
STATE_LOCK = threading.Lock()


def vendor_of(path: str) -> str:
    """Hersteller-ID aus BlueZ' Modalias ("bluetooth:v004Cp200EdD415")."""
    try:
        out = subprocess.run(
            ["busctl", "--system", "get-property", "org.bluez", path,
             "org.bluez.Device1", "Modalias"],
            capture_output=True, text=True, timeout=2,
        ).stdout
    except (OSError, subprocess.SubprocessError):
        return ""
    hit = re.search(r"v([0-9a-fA-F]{4})p", out)
    return hit.group(1).lower() if hit else ""


def device_name(path: str) -> str:
    try:
        out = subprocess.run(
            ["busctl", "--system", "get-property", "org.bluez", path,
             "org.bluez.Device1", "Name"],
            capture_output=True, text=True, timeout=2,
        ).stdout
    except (OSError, subprocess.SubprocessError):
        return ""
    return out.split('"')[1] if '"' in out else ""


def is_apple(path: str, name: str) -> bool:
    if vendor_of(path) == "004c":
        return True
    return bool(APPLE_NAMES.search(name))


def parse_battery(packet: bytes) -> dict | None:
    """Batteriepaket: 04 00 04 00 04 00 <n> (<typ> 01 <level> <status> 01)*n

    Das Zaehlbyte ist nicht immer verlaesslich (aeltere Firmware zaehlt
    gelegentlich falsch); deshalb bis zum Paketende lesen.
    """
    if len(packet) < 12 or packet[:6] != BATTERY_HEADER:
        return None
    count = (len(packet) - 7) // 5
    pos = 7
    found: dict[str, dict] = {}
    for _ in range(count):
        if pos + 5 > len(packet):
            break
        kind, spacer, level, status, end = packet[pos:pos + 5]
        pos += 5
        part = PARTS.get(kind)
        if part is None or spacer != 0x01 or end != 0x01:
            continue
        found[part] = {
            "level": max(0, min(100, level)),
            "charging": status == CHARGING,
            "connected": status != DISCONNECTED and level > 0,
        }
    return found or None


def connect(address: str) -> socket.socket:
    sock = socket.socket(socket.AF_BLUETOOTH, socket.SOCK_SEQPACKET,
                         socket.BTPROTO_L2CAP)
    sock.settimeout(5)
    sock.connect((address, PSM))
    for packet in (HANDSHAKE, FEATURES, NOTIFY):
        sock.send(packet)
        time.sleep(0.15)
    sock.settimeout(1.0)
    return sock


def read_battery(address: str) -> dict | None:
    sock = connect(address)
    try:
        deadline = time.monotonic() + 7
        while time.monotonic() < deadline:
            try:
                data = sock.recv(2048)
            except socket.timeout:
                continue
            if not data:
                break
            battery = parse_battery(data)
            if battery:
                return battery
        return None
    finally:
        sock.close()


def load_state() -> dict:
    try:
        with open(STATE, encoding="utf-8") as handle:
            return json.load(handle)
    except (OSError, ValueError):
        return {}


def save_state(state: dict) -> None:
    try:
        os.makedirs(os.path.dirname(STATE), exist_ok=True)
        temp = STATE + ".tmp"
        with open(temp, "w", encoding="utf-8") as handle:
            json.dump(state, handle, ensure_ascii=False)
        os.replace(temp, STATE)
    except OSError:
        pass


def merge_cached(address: str, fresh: dict | None, cache: dict) -> dict:
    """Frische Werte ueber den letzten bekannten Stand legen.

    Ein geschlossenes Case meldet "getrennt" ohne Ladestand. Dann bleibt der
    zuletzt bekannte Prozentwert stehen (stale=true), wie in iOS.
    """
    previous = cache.get(address, {})
    result: dict[str, dict] = {}
    for part in ("left", "right", "case"):
        fresh_part = (fresh or {}).get(part)
        old = previous.get(part)
        if fresh_part and fresh_part["connected"]:
            result[part] = {"level": fresh_part["level"],
                            "charging": fresh_part["charging"], "stale": False}
        elif old and isinstance(old.get("level"), int) and old["level"] > 0:
            result[part] = {"level": old["level"],
                            "charging": bool(fresh_part and fresh_part["charging"]),
                            "stale": True}
        elif fresh_part and fresh_part["level"] > 0:
            result[part] = {"level": fresh_part["level"],
                            "charging": fresh_part["charging"], "stale": True}
    return result


def remember(address: str, merged: dict, cache: dict) -> None:
    with STATE_LOCK:
        cache[address] = {part: {"level": value["level"]}
                          for part, value in merged.items()}
        save_state(cache)


def emit(address: str, merged: dict) -> None:
    if not merged:
        return
    with PRINT_LOCK:
        print(json.dumps({address: merged}, ensure_ascii=False), flush=True)


def follow_device(address: str, cache: dict) -> None:
    """Haelt die AAP-Verbindung offen und meldet jede Batterieaenderung.

    Alle 10 s wird die Benachrichtigung erneut angefordert. Das Geraet
    antwortet darauf sofort mit dem aktuellen Stand – ohne diese Auffrischung
    kaeme eine Meldung nur etwa jede Minute.
    """
    first = True
    last = None
    while not STOP.is_set():
        sock = None
        try:
            sock = connect(address)
            request_at = time.monotonic()
            if first:
                # Direkt den letzten bekannten Stand zeigen, statt bis zur
                # ersten Meldung des Geraets leer zu bleiben.
                with STATE_LOCK:
                    cached = merge_cached(address, None, cache)
                emit(address, cached)
                last = cached
                first = False
            while not STOP.is_set():
                now = time.monotonic()
                if now - request_at >= 10:
                    sock.send(NOTIFY)
                    request_at = now
                try:
                    data = sock.recv(2048)
                except socket.timeout:
                    continue
                if not data:
                    break
                battery = parse_battery(data)
                if not battery:
                    continue
                with STATE_LOCK:
                    merged = merge_cached(address, battery, cache)
                if merged != last:
                    remember(address, merged, cache)
                    last = merged
                # Jede Antwort melden (Herzschlag), auch wenn sich nichts
                # geaendert hat – QML bindet nur bei echten Aenderungen neu.
                emit(address, merged)
        except socket.timeout:
            continue
        except (OSError, ValueError):
            pass
        finally:
            if sock is not None:
                sock.close()
        if not STOP.is_set():
            STOP.wait(4)


def parse_args(args: list[str]) -> list[tuple[str, str]]:
    devices: list[tuple[str, str]] = []
    for arg in args:
        address, _, path = arg.partition("|")
        address = address.strip().upper()
        if address:
            devices.append((address, path.strip()))
    return devices


def once(devices: list[tuple[str, str]]) -> int:
    cache = load_state()
    result: dict[str, dict] = {}
    for address, path in devices:
        name = device_name(path)
        if not is_apple(path, name):
            continue
        try:
            fresh = read_battery(address)
        except (OSError, socket.timeout):
            fresh = None
        with STATE_LOCK:
            merged = merge_cached(address, fresh, cache)
        if merged:
            result[address] = merged
            remember(address, merged, cache)
    json.dump(result, sys.stdout, ensure_ascii=False)
    return 0


def kill_stale() -> None:
    """Alte Helfer beenden, bevor eine neue Verbindung aufgebaut wird.

    Quickshell laesst beim Reload der Shell gelegentlich den alten Prozess
    verwaisen; der haelt die einzige AAP-Verbindung und der neue bekommt
    keine Meldungen mehr. Deshalb beim Start alle anderen --follow-Instanzen
    dieses Skripts beenden und kurz warten.
    """
    me = os.getpid()
    victims: list[int] = []
    for entry in os.listdir("/proc"):
        if not entry.isdigit():
            continue
        pid = int(entry)
        if pid == me:
            continue
        try:
            with open(f"/proc/{pid}/cmdline", "rb") as handle:
                cmd = handle.read().replace(b"\0", b" ").decode("utf-8", "replace")
        except OSError:
            continue
        if "aap_battery.py" in cmd and "--follow" in cmd:
            try:
                os.kill(pid, signal.SIGTERM)
                victims.append(pid)
            except OSError:
                pass
    deadline = time.monotonic() + 2.5
    while victims and time.monotonic() < deadline:
        victims = [pid for pid in victims if os.path.exists(f"/proc/{pid}")]
        if victims:
            time.sleep(0.1)


def follow(devices: list[tuple[str, str]]) -> int:
    kill_stale()
    apple = [(address, path) for address, path in devices
             if is_apple(path, device_name(path))]
    if not apple:
        return 3   # kein Apple-Geraet – QML startet bis zur naechsten Aenderung nicht neu

    cache = load_state()
    threads = [threading.Thread(target=follow_device, args=(address, cache), daemon=True)
               for address, _ in apple]
    for thread in threads:
        thread.start()
    STOP.wait()
    for thread in threads:
        thread.join(timeout=2)
    return 0


def main() -> int:
    follow_mode = "--follow" in sys.argv[1:]
    args = [arg for arg in sys.argv[1:] if arg != "--follow"]

    if follow_mode:
        signal.signal(signal.SIGTERM, lambda *_: STOP.set())
        signal.signal(signal.SIGINT, lambda *_: STOP.set())
        return follow(parse_args(args))

    signal.alarm(30)   # Notbremse: die Shell darf nie auf uns warten
    return once(parse_args(args))


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception as error:  # noqa: BLE001 – nie mit Traceback in die Shell
        print(f"aap_battery: {error}", file=sys.stderr)
        sys.exit(0)
