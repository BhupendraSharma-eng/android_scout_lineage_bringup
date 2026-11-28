#!/usr/bin/env bash
set -eu
if (( $# != 1 )); then
    echo "Usage: $0 <outdir>" >&2
    exit 2
fi
mkdir -p -- "$1"
exec python3 - "$1" <<'PY'
import json
import os
from pathlib import Path
import re
import subprocess
import sys

out = Path(sys.argv[1])
checks = []
timeout = float(os.environ.get("ADB_QUERY_TIMEOUT", "8"))


def query(*args):
    try:
        result = subprocess.run(["adb", "shell", *args], capture_output=True,
                                text=True, errors="replace", timeout=timeout)
    except (OSError, subprocess.TimeoutExpired):
        return None
    data = result.stdout.strip()
    if result.returncode or not data or re.search(
        r"(?im)(?:^\s*(?:can't find service|permission denial|permission denied|unknown command|no shell command implementation)|exception occurred while executing)",
        data,
    ):
        return None
    return data


def fields(data, pattern):
    if not data:
        return []
    return sorted(set(match[1].strip() for match in re.finditer(pattern, data, re.I | re.M)
                      if match[1].strip()))


def add(name, status, evidence):
    checks.append(dict(name=name, status=status, evidence=" ".join(evidence.split())[:240]))


def check(name, available, evidence, missing):
    add(name, "SKIP" if not available else "PASS" if evidence else "FAIL",
        evidence or (missing if available else "Query unavailable"))


props = query("getprop")
services = query("service", "list")
hals = query("lshal")


def prop(name):
    found = fields(props, rf"^\[{re.escape(name)}\]:\s*\[([^\]]*)\]")
    return found[0] if found else ""


def service(name):
    return bool(re.search(rf"(?m)^\s*\d+\s+{re.escape(name)}\s*:", services or ""))


def hal(pattern):
    return fields("\n".join(filter(None, (services, hals))), pattern)


def hal_check(name, pattern, supplemental=""):
    matches = hal(pattern)
    check(name, services or hals or supplemental,
          ", ".join(matches[:3]) or supplemental, "HAL not listed")


display = query("dumpsys", "display")
rates = fields(display, r"\b(?:fps|refreshRate|vsyncRate)\s*[=:]\s*([\d.]+)")
modes = fields(display, r"\b(\d{3,5}\s*x\s*\d{3,5})\b")
pairs = fields(display, r"(width=\d+,\s*height=\d+)")
info = []
if modes or pairs:
    info.append("Modes " + ", ".join((modes or pairs)[:6]))
if rates:
    info.append("Rates " + ", ".join(rates) + " Hz")
check("Display modes and refresh rates", display, " · ".join(info), "No display modes found")

inputs = query("dumpsys", "input")
touch = fields(inputs, r"^\s*(\d+: .*?(?:touchscreen|touch screen|goodix|fts_ts|focaltech|novatek).*?)$")
touch_source = any(int(value, 16) & 0x1002 == 0x1002
                   for value in fields(inputs, r"^\s*Sources?:\s*0x([0-9a-f]+)"))
check("Touch input", inputs, ", ".join(touch[:3]) or ("Touchscreen input source 0x1002" if touch_source else ""),
      "No touchscreen input device found")

wifi = query("dumpsys", "wifi")
wifi_status = query("cmd", "wifi", "status")
wifi_hal = hal(r"((?:android\.hardware\.wifi(?:@|\.)[^\s,:]+))")
wifi_started = re.search(r"(?im)^.*(?:Wifi HAL is started|mIsVendorHalStarted\s*[:=]\s*true).*$", wifi or "")
check("Wi-Fi HAL", wifi or services or hals,
      ", ".join(wifi_hal[:3]) or (wifi_started[0] if wifi_started else ""), "Wi-Fi HAL not found")
scan_rows = len(re.findall(r"(?im)^\s*(?:[0-9a-f]{2}:){5}[0-9a-f]{2}\s+\d{4}\s+-?\d+", wifi or ""))
scan_counts = fields(wifi, r"(?:scan results size|scanResults\.size\(\)|scan results count)\s*[=:]\s*(\d+)")
if scan_counts:
    scan_rows = max(scan_rows, max(map(int, scan_counts)))
wifi_disabled = bool(re.search(r"(?i)wi-?fi is disabled", wifi_status or wifi or ""))
if wifi_disabled and not scan_rows:
    add("Wi-Fi cached scan results", "SKIP", "Wi-Fi disabled")
else:
    check("Wi-Fi cached scan results", wifi, f"{scan_rows} cached scan result rows" if scan_rows else "",
          "No cached scan results found")

bluetooth = query("dumpsys", "bluetooth_manager")
bt_state = fields(bluetooth, r"^\s*(?:state|enabled)\s*:\s*(\w+)")
bt_hal = hal(r"(android\.hardware\.bluetooth(?:@|\.)[^\s,:]+)")
check("Bluetooth HAL and state", bluetooth or hals or services,
      " · ".join(filter(None, (", ".join(bt_hal[:2]) or ("Bluetooth manager reports ON" if "ON" in bt_state else ""),
                               "State " + ", ".join(bt_state) if bt_state and bt_hal else ""))),
      "Bluetooth HAL not verified" + (f", manager state {', '.join(bt_state)}" if bt_state else ""))

registry = query("dumpsys", "telephony.registry")
sim = prop("gsm.sim.state")
if not sim:
    sim = ", ".join(fields(registry, r"\b(?:mSimState|simState)\s*[=:]\s*([\w,]+)"))
voice = fields(registry, r"\b(?:mVoiceRegState|voiceRegState)\s*=\s*([\w()]+)")
signal = fields(registry, r"\b(?:mSignalStrength|signalStrength)\s*=\s*([^\n]{1,100})")
radio = ", ".join(part for part in (f"SIM {sim}" if sim else "", f"Voice {', '.join(voice)}" if voice else "",
                                   f"Signal {signal[0]}" if signal else "") if part)
check("Telephony", services, "phone and isub present" + (f" · {radio}" if radio else "")
      if service("phone") and service("isub") else "", "Missing phone or isub service")

ims = query("dumpsys", "ims")
registered = bool(re.search(r"(?im)\b(?:mRegistered|registered|isRegistered|mImsRegistered|imsRegistered)\s*[:=]\s*true\b|\b(?:registration(?:State)?|mRegistrationState)\s*[:=]\s*(?:registered|2)\b", ims or ""))
check("IMS registration", ims, "IMS registered" if registered else "",
      "IMS registration not reported as active")

audio = query("dumpsys", "media.audio_flinger")
outputs = fields(audio, r"^\s*((?:Output thread|Playback thread|Output device|Devices:).*?)\s*$")
check("Audio outputs", audio, ", ".join(outputs[:3]), "No AudioFlinger output threads or devices found")
hal_check("Audio HAL", r"(android\.hardware\.audio(?:@|\.)[^\s,:]+|vendor\.mediatek\.hardware\.audio\.IMtkAudio/default)")

camera = query("dumpsys", "media.camera")
counts = fields(camera, r"Number of (?:normal )?(?:camera devices|cameras)\s*[:=]\s*(\d+)")
camera_count = max(map(int, counts), default=0)
check("Camera", camera, f"{camera_count} cameras" if camera_count else "", "No camera devices reported")

sensors = query("dumpsys", "sensorservice")
sensor_rows = fields(sensors, r"^\s*(0x[0-9a-f]+\s*[|)].*)$")
if not sensor_rows:
    sensor_rows = fields(sensors, r"^\s*([^\n]+\|\s*(?:type:\s*)?android\.sensor\.[^\n]+)$")
sensor_types = [label for label, pattern in (
    ("accelerometer", "acceleromet"), ("gyroscope", "gyroscop"),
    ("magnetometer", "magnetomet|magnetic_field"), ("proximity", "proximity"),
    ("light", r"\blight\b"),
) if re.search(pattern, "\n".join(sensor_rows), re.I)]
sensor_counts = fields(sensors, r"(?:total (?:number of )?sensors|sensor count|number of sensors)\s*[:=]\s*(\d+)")
sensor_count = max(map(int, sensor_counts), default=len(sensor_rows))
check("Sensors", sensors, f"{sensor_count} sensors · {', '.join(sensor_types) or 'Key types unreported'}"
      if sensor_count else "", "No sensors enumerated")

fingerprint = query("dumpsys", "fingerprint")
fps = fields(fingerprint, r"(\b(?:sensorId\s*[:=]\s*\d+|Sensor ID\s*[:=]?\s*\d+|FingerprintSensorProperties[^\n]*))")
check("Fingerprint sensor", fingerprint, ", ".join(fps[:3]), "No sensor properties found")
hal_check("Vibrator HAL", r"(android\.hardware\.vibrator(?:@|\.)[^\s,:]+)")
lights = query("dumpsys", "lights")
backlight = fields(lights, r"^\s*(.*(?:backlight|lightType=0|type=BACKLIGHT).*)$")
hal_check("Lights and backlight", r"(android\.hardware\.(?:light|lights)(?:@|\.)[^\s,:]+)", ", ".join(backlight[:2]))
hal_check("GNSS HAL", r"(android\.hardware\.gnss(?:@|\.)[^\s,:]+)")

sku = prop("ro.boot.product.hardware.sku") or prop("ro.vendor.product.hardware.sku.variant") or prop("ro.boot.hardware.sku")
if not services:
    add("NFC", "SKIP", "Service list unavailable")
elif sku.lower() == "d":
    add("NFC", "FAIL" if service("nfc") else "PASS",
        "NFC service present on SKU d" if service("nfc") else "NFC service absent as expected on SKU d")
elif sku:
    check("NFC", services, f"NFC service present on SKU {sku}" if service("nfc") else "",
          f"NFC service absent on SKU {sku}")
else:
    add("NFC", "PASS" if service("nfc") else "SKIP",
        "NFC service present" if service("nfc") else "NFC service absent, SKU unavailable")

check("USB", props, prop("sys.usb.state"), "sys.usb.state missing")
battery = query("dumpsys", "battery")
battery_fields = fields(battery, r"^\s*((?:AC powered|USB powered|Wireless powered|status|level)\s*:\s*[^\n]+)")
check("Battery and charging", battery, ", ".join(battery_fields), "No battery status fields found")

thermal = query("dumpsys", "thermalservice")
thermal_fields = fields(thermal, r"^\s*(HAL Ready\s*[:=]\s*true|Temperature\{[^\n]+)")
hal_check("Thermal HAL", r"(android\.hardware\.thermal(?:@|\.)[^\s,:]+)", ", ".join(thermal_fields[:2]))
hal_check("Power HAL", r"(android\.hardware\.power(?:@|\.)[^\s,:]+)")
keystore = query("service", "check", "android.system.keystore2.IKeystoreService/default")
legacy = query("service", "check", "android.security.keystore")
keymint = hal(r"(android\.hardware\.(?:security\.keymint|keymaster)(?:@|\.)[^\s,:]+)")
checks_found = [item for item in (keystore, legacy) if item and re.search(r":\s*found\b", item)]
check("Keystore and KeyMint", services or hals or keystore or legacy,
      " · ".join([*checks_found, *keymint[:2]]) if checks_found and keymint else "",
      "Keystore or KeyMint HAL missing" + (" · " + " · ".join([*checks_found, *keymint[:2]])
                                            if checks_found or keymint else ""))

drm = query("dumpsys", "media.drm")
for scheme in ("clearkey", "widevine"):
    uuid = {"clearkey": "e2719d58-a985-b3c9-781a-b030af78d30e",
            "widevine": "edef8ba9-79d6-4ace-a3c8-27dcd51d21ed"}[scheme]
    present = re.search(rf"(?i)(?:{scheme}|{uuid})", drm or "") or hal(
        rf"(android\.hardware\.drm[^\s,:]*/{scheme}\b)")
    check("DRM " + scheme, drm or hals or services, scheme + " listed" if present else "",
          scheme + " not listed")

codec = query("dumpsys", "media.codec")
player = query("dumpsys", "media.player")
codec_names = fields("\n".join(filter(None, (codec, player))),
                     r"\b((?:c2|OMX)\.[a-z0-9_.-]+)")
codec_counts = fields("\n".join(filter(None, (codec, player))),
                      r"(?:number of codecs|codec count)\s*[:=]\s*(\d+)")
codec_count = max(map(int, codec_counts), default=len(codec_names))
check("Codecs", codec or player, f"{codec_count} codec names or entries reported" if codec_count else "",
      "No codec enumeration in dumps")
crypto = prop("ro.crypto.state")
check("Encryption", props, crypto if crypto == "encrypted" else "", crypto or "ro.crypto.state missing")
selinux = query("getenforce")
check("SELinux", selinux, selinux if selinux == "Enforcing" else "", selinux or "Mode unavailable")
kernel = query("uname", "-r")
check("Kernel version", kernel, kernel, "Version unavailable")
check("Build fingerprint", props, prop("ro.build.fingerprint"), "ro.build.fingerprint missing")

(out / "smoke.json").write_text(json.dumps(checks, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
lines = ["# Smoke test", "", "| Check | Status | Evidence |", "| --- | --- | --- |"]
for item in checks:
    cells = [item[key].replace("|", "\\|") for key in ("name", "status", "evidence")]
    lines.append("| " + " | ".join(cells) + " |")
(out / "smoke.md").write_text("\n".join(lines) + "\n", encoding="utf-8")
PY
