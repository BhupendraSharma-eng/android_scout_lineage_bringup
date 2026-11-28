# Scout bring-up tools

Run from this directory with Bash, Python 3.8+, GNU coreutils and Android Platform Tools (`adb`). Set `ANDROID_SERIAL` if multiple devices are attached.

```sh
./iterate.sh first-boot
BOOT_WATCH_TIMEOUT=180 ./iterate.sh sensors-fix

./boot_watch.sh runs/manual 600
./smoke_test.sh runs/manual
./triage.py runs/manual
```

Use `boot_watch.sh` and `iterate.sh` only with the Scout userdebug bring-up build. The watcher requests `adb root`, which can restart adbd. The smoke test uses read-only queries and can run independently on stock Android.

## Outputs

- `events.txt` records UTC timestamps, boot milestones, ADB disconnects and reconnects, and confirmed reboot counts. The watcher confirms reboots using kernel boot IDs. Three reconnects also produce a possible bootloop event.
- `logcat.txt` and `dmesg.txt` hold live streams. `properties.txt` holds the latest polled boot, init and bootloader properties.
- `collected/` holds final diagnostics and pull results. The watch timeout controls monitoring. Bounded collection attempts can continue after it expires. Collection depends on ADB connectivity and access to device diagnostics. DropBox output retains the last 50 entry headers and their contents when the device emits the standard timestamp format.
- `TRIAGE.md` and `triage.json` show the highest observed boot stage and up to 15 findings per section, ranked by count. References are relative to the run directory. Review SELinux suggestions against the expected labels and device policy.
- `smoke.md` and `smoke.json` contain the same checklist. PASS indicates the queried evidence was present, FAIL indicates an unmet expectation, and SKIP indicates an unavailable query or a check without enough context. Wi-Fi uses cached results and does not initiate a scan.
- `runs/<iter_name>/DIFF.md` compares against the most recently completed iteration in `runs/`. Differences include issue presence and smoke status or evidence changes. Issue presence uses the full capture, including findings below the report cutoff. A resolved item means the pattern was absent from the latest capture. Use a fresh iteration name for each run.

## Offline tests

Run `bash tests/offline.sh`. It injects a fake `adb` through PATH and uses fixtures to exercise capture, smoke parsing, deterministic triage and iteration diffs.
