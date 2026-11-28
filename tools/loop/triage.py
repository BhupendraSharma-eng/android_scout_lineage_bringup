#!/usr/bin/env python3
"""Rank boot failures in an adb capture."""
import argparse
from collections import Counter
import json
from pathlib import Path
import re

RULES = {
    "Native crashes": [
        (r"Fatal signal\s+(\d+\s*\([^)]+\)).*?\(pid\s+\d+\s+\(([^)]+)\)", "Inspect the crashing process backtrace."),
        (r"Fatal signal\s+(\d+\s*\([^)]+\))", "Inspect the crashing process backtrace."),
        (r'(CANNOT LINK EXECUTABLE.*|dlopen failed.*|cannot locate symbol.*|undefined symbol.*|symbol lookup error.*)', "Check the named library, symbol and linker namespace against vendor dependencies."),
    ],
    "ANRs": [
        (r'ANR in\s+([^\s,]+)', "Inspect the main thread and blocked Binder calls."),
        (r'am_anr\s*:\s*\[\d+,\d+,([^,\]]+)', "Inspect the main thread and blocked Binder calls."),
        (r'(?:^|\s)Cmd line:\s*(\S+)', "Inspect the ANR trace for blocked threads."),
    ],
    "Init": [
        (r"Service '([^']+)' \(pid \d+\) exited", "Inspect the service exit status and preceding logs."),
        (r"Service '([^']+)' .*?crashed \d+ times", "Inspect this service's crash loop and dependencies."),
        (r"critical process '([^']+)' (?:exited|crashed) \d+ times", "Inspect this service's crash loop and dependencies."),
        (r"Service '([^']+)' .*?restart", "Inspect this service's crash loop and dependencies."),
        (r"(Command .*?\b(?:failed|took .*? and failed).*|(?:cannot|could not) (?:exec|start service|find).*|(?:No such file|not found).*\.rc.*)", "Check the rc command, service binary and mount timing."),
    ],
    "HALs and VINTF": [
        (r'(?:Could not find\s+|waiting for (?:service\s+)?|waited one second for\s+)([\w./:@-]+)', "Compare the registered instance with the manifest and client request."),
        (r'([\w./:@-]+)\s+(?:is\s+)?not declared in (?:the\s+)?VINTF', "Check the instance declaration in the device manifest."),
        (r'(.*(?:VINTF|checkvintf).*(?:fail|incompatib|error|cannot).*)', "Compare the vendor manifest and framework compatibility matrix."),
    ],
    "Kernel": [
        (r'(.*(?:module.*(?:fail|unknown symbol|invalid format)|Unknown symbol|insmod.*(?:fail|error)|firmware.*(?:fail|error|not found)|probe.*failed|\bBUG:|\bWARNING:|\bWARN(?:_ON|:)|\bOops:|thermal.*(?:shutdown|critical)).*)', "Check the driver, firmware or kernel trace around this line."),
    ],
}
STAGES = ("No boot milestone observed", "ADB available", "Zygote started",
          "System server started", "Boot completed")


def report(root, limit=15):
    sections = {name: {} for name in (
        "Native crashes", "Java crashes", "ANRs", "Init", "HALs and VINTF",
        "SELinux", "Kernel", "Boot stability")}
    stage = {"name": STAGES[0], "first": None}
    rank = 0

    def advance(level, ref):
        nonlocal rank
        if level > rank:
            rank = level
            stage.update(name=STAGES[level], first=ref)

    def add(section, key, ref, hint, **extra):
        entry = sections[section].setdefault(
            key, dict(issue=key, count=0, first=ref, hint=hint, **extra))
        entry["count"] += 1

    paths = [root / name for name in ("events.txt", "logcat.txt", "dmesg.txt")]
    for folder in ("tombstones", "anr", "pstore"):
        paths.extend(sorted((root / "collected" / folder).rglob("*")))
    paths.extend(root / "collected" / name for name in
                 ("logcat.txt", "dmesg.txt", "dropbox.txt", "getprop.txt"))
    previous = {"logcat.txt": Counter(), "dmesg.txt": Counter()}
    for path in paths:
        if not path.is_file() or path.suffix == ".pb":
            continue
        relative = path.relative_to(root).as_posix()
        lines = path.read_text(errors="replace").splitlines()
        seen = Counter()
        for index, line in enumerate(lines):
            ref = f"{relative}:{index + 1}"
            if path.name in previous:
                seen[line] += 1
                if relative.startswith("collected/") and seen[line] <= previous[path.name][line]:
                    continue
            if relative == "events.txt":
                for token, level in (("first adb seen", 1), ("zygote started", 2),
                                     ("system_server started", 3), ("boot_completed", 4)):
                    if re.search(rf"\s{token}$", line):
                        advance(level, ref)
                for token, hint in (
                    ("adb disconnected", "Check transport stability and correlate with kernel reboot events."),
                    ("adb reconnected", "Correlate repeated reconnects with boot ID changes."),
                    ("kernel reboot detected", "Compare pstore and kernel logs across boots."),
                ):
                    if token in line:
                        add("Boot stability", token, ref, hint)
                continue
            if re.search(r'\[sys\.boot_completed\]: \[1\]|\bBOOT_COMPLETED broadcast finished\b', line, re.I):
                advance(4, ref)
            elif re.search(r'\b(?:boot_progress_system_run\s*:|SystemServer\s*:.*(?:start|entered|init))', line, re.I):
                advance(3, ref)
            elif re.search(r"\[init\.svc\.zygote(?:64)?\]: \[running\]|\bZygote\s*:.*(?:started|start up|preload)", line, re.I):
                advance(2, ref)

            msg = re.sub(r'^\d\d-\d\d\s+\S+\s+\d+\s+\d+\s+[A-Z]\s+[^:]+:\s*', '', line)
            msg = re.sub(r'^\s*(?:<\d+>)?\[\s*\d+\.\d+\]\s*', '', msg)
            if "FATAL EXCEPTION" in msg:
                context = []
                prefix = re.match(r'^\d\d-\d\d\s+\S+\s+(\d+)\s+\d+\s+[A-Z]\s+([^:]+):', line)
                for candidate in lines[index + 1:index + 20]:
                    if "FATAL EXCEPTION" in candidate:
                        break
                    if prefix:
                        candidate_prefix = re.match(
                            r'^\d\d-\d\d\s+\S+\s+(\d+)\s+\d+\s+[A-Z]\s+([^:]+):', candidate)
                        if not candidate_prefix or candidate_prefix.groups() != prefix.groups():
                            continue
                    context.append(candidate)
                process = next((m[1] for item in context
                                if (m := re.search(r'Process:\s*([^,]+),\s*PID:', item))), "unknown process")
                frames = [m[1] for item in context
                          if (m := re.search(r'\bat\s+([\w.$]+\([^)]*\))', item))][:3]
                add("Java crashes", f"{process} · {msg.strip()}", ref,
                    "Inspect the exception and first application frame.", frames=frames)
            if relative.startswith("collected/tombstones/"):
                match = re.search(r'>>>\s*(.*?)\s*<<<', msg)
                if match:
                    add("Native crashes", f"Tombstone: {match[1]}", ref,
                        "Inspect the signal, abort message and backtrace.")
            for section, rules in RULES.items():
                if section == "ANRs" and not relative.startswith("collected/anr/") and "ANR" not in msg and "am_anr" not in line:
                    continue
                if section == "HALs and VINTF" and not re.search(r'servicemanager|wait(?:ing)? for service|\bHAL\b|VINTF|checkvintf', line, re.I):
                    continue
                for pattern, hint in rules:
                    match = re.search(pattern, msg if "am_anr" not in line else line, re.I)
                    if match:
                        key = " · ".join(part.strip() for part in match.groups())
                        add(section, key, ref, hint)
                        break
            denial = re.search(r'avc:\s+denied\s+\{([^}]+)\}', line)
            if denial:
                fields = dict(re.findall(r'\b(scontext|tcontext|tclass)=([^\s]+)', line))
                if len(fields) == 3:
                    src, dst = fields["scontext"], fields["tcontext"]
                    cls = fields["tclass"]
                    perms = " ".join(sorted(set(denial[1].split())))
                    if len(src.split(":")) >= 3 and len(dst.split(":")) >= 3:
                        source_type, target_type = src.split(":")[2], dst.split(":")[2]
                        rule = f"allow {source_type} {target_type}:{cls} {{ {perms} }};"
                        add("SELinux", f"{src} → {dst} {cls} {{ {perms} }}", ref,
                            "Verify service and object labels before considering this rule.", rule=rule)
        if path.name in previous and "/" not in relative:
            previous[path.name] = seen
    return {
        "boot_stage": stage,
        "sections": {name: sorted(items.values(), key=lambda item: (-item["count"], item["issue"]))[:limit]
                     for name, items in sections.items()},
    }


def markdown(data):
    stage = data["boot_stage"]
    lines = ["# Boot triage", "", f"**Highest stage observed:** {stage['name']}"]
    if stage["first"]:
        lines[-1] += f" (`{stage['first']}`)"
    for name, items in data["sections"].items():
        lines.extend(["", f"## {name}", ""])
        if not items:
            lines.append("None observed.")
        for item in items:
            lines.append(f"- **{item['count']}×** {item['issue']} (`{item['first']}`). {item['hint']}")
            if item.get("frames"):
                lines.append("  Frames: " + " → ".join(item["frames"]))
            if "rule" in item:
                lines.append(f"  Suggested rule: `{item['rule']}`")
    return "\n".join(lines) + "\n"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("outdir", type=Path)
    root = parser.parse_args().outdir
    data = report(root)
    (root / "TRIAGE.md").write_text(markdown(data), encoding="utf-8")
    (root / "triage.json").write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
