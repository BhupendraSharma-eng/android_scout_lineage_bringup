#!/usr/bin/env bash
set -euo pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."
work=$(mktemp -d "$PWD/tests/.offline.XXXXXX")
trap 'rm -rf -- "$work"' EXIT
export FIXTURES="$PWD/tests/fixtures"
cp boot_watch.sh smoke_test.sh triage.py iterate.sh "$work/"
mkdir "$work/bin"
cat > "$work/bin/adb" <<'ADB'
#!/usr/bin/env bash
case "$*" in
    'wait-for-device') exit 0 ;;
    root) echo 'adbd already running as root' ;;
    'shell getprop')
        if [[ $FIXTURE != reboot ]]; then printf '[sys.boot_completed]: [1]\n'; fi
        printf '[init.svc.zygote]: [running]\n[ro.boot.hardware.sku]: [d]\n'
        printf '[sys.usb.state]: [adb]\n[gsm.sim.state]: [READY]\n[ro.crypto.state]: [encrypted]\n'
        printf '[ro.build.fingerprint]: [scout/fixture/%s]\n' "$FIXTURE"
        ;;
    'shell cat /proc/sys/kernel/random/boot_id')
        count=0
        if [[ $FIXTURE == reboot ]]; then
            if [[ -f reboot_ids ]]; then read -r count < reboot_ids; fi
            printf '%s\n' "$((count + 1))" > reboot_ids
        fi
        printf '11111111-1111-1111-1111-%012d\n' "$count"
        ;;
    'shell pidof system_server') echo 100 ;;
    'logcat -b all -v threadtime'|'logcat -b all -d -v threadtime')
        log=$FIXTURE
        if [[ $log == reboot ]]; then log=early; fi
        cat "$FIXTURES/$log.log"
        ;;
    'shell dmesg'|'shell dmesg -w') cat "$FIXTURES/kernel.log" ;;
    'shell service list') printf '0 phone: [phone]\n1 isub: [isub]\n2 android.hardware.power.IPower/default: [power]\n' ;;
    'shell dumpsys display') echo 'width=1220, height=2712, fps=120.0' ;;
    'shell dumpsys input') printf 'Device 2\n    Sources: 0x00001002\n' ;;
    'shell dumpsys wifi') printf 'Wifi HAL is started\n  00:11:22:33:44:55 2437 -55\n' ;;
    'shell cmd wifi status') echo 'Wifi is enabled' ;;
    'shell dumpsys telephony.registry') echo 'mVoiceRegState=0(IN_SERVICE), mSignalStrength=SignalStrength LTE -95' ;;
    'shell dumpsys media.camera')
        if [[ $FIXTURE == early ]]; then echo 'Number of camera devices: 0'; else echo 'Number of camera devices: 2'; fi ;;
    'shell getenforce') echo 'Enforcing' ;;
    'shell uname -r') echo '6.1.0-fixture' ;;
    'shell dumpsys dropbox --print')
        for ((i=0;i<55;i++)); do printf '2026-11-28 00:00:%02d example (text)\nbody\n' "$i"; done ;;
    'pull /data/tombstones/.'*)
        if [[ $FIXTURE == early ]]; then
            echo 'pid: 101, tid: 101, name: scout  >>> /vendor/bin/hw/scout <<<' > "$3/tombstone_00"
        fi ;;
    *) exit 1 ;;
esac
ADB
chmod +x "$work/bin/adb"
export PATH="$work/bin:$PATH"
cd "$work"
FIXTURE=early ./iterate.sh early
FIXTURE=later ./iterate.sh later
FIXTURE=reboot ./boot_watch.sh reboot 15
cp runs/early/triage.json expected.json
cp runs/early/TRIAGE.md expected.md
./triage.py runs/early
cmp expected.json runs/early/triage.json
cmp expected.md runs/early/TRIAGE.md
python3 - <<'PY'
import json
from pathlib import Path

early = Path("runs/early")
later = Path("runs/later")
reboots = Path("reboot/events.txt").read_text()
assert reboots.count("kernel reboot detected") == 3
assert "watch finished (3 reboots detected)" in reboots
data = json.loads((early / "triage.json").read_text())
assert data["boot_stage"]["name"] == "Boot completed"
sections = data["sections"]
assert sections["Init"][0]["count"] == 2
assert sections["SELinux"][0]["count"] == 2
assert sections["SELinux"][0]["rule"] == "allow hal_power_default sysfs:file { read write };"
assert any("initScout" in item["issue"] and "libscout.so" in item["issue"]
           for item in sections["Native crashes"])
assert any("Tombstone:" in item["issue"] for item in sections["Native crashes"])
assert len(sections["Kernel"]) == 2
assert len(sections["HALs and VINTF"]) == 1
assert sum(line.startswith("2026-") for line in
           (early / "collected/dropbox.txt").read_text().splitlines()) == 50
later_data = json.loads((later / "triage.json").read_text())
assert later_data["sections"]["Java crashes"][0]["frames"] == ["org.example.scout.Main.start(Main.java:10)"]
assert later_data["sections"]["ANRs"][0]["issue"] == "org.example.sensor"
diff = (later / "DIFF.md").read_text()
assert "## New issues" in diff and "org.example.scout" in diff
assert "## Resolved issues" in diff and "initScout" in diff
assert "**Camera** · FAIL" in diff and "PASS (2 cameras)" in diff
smoke = {item["name"]: item["status"] for item in json.loads((later / "smoke.json").read_text())}
for name in ("Display modes and refresh rates", "Touch input", "Wi-Fi cached scan results",
             "Telephony", "Camera", "NFC"):
    assert smoke[name] == "PASS", (name, smoke[name])
assert smoke["IMS registration"] == "SKIP"
print("Offline fixture checks passed")
PY
