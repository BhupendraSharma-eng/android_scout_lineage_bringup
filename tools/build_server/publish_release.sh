#!/bin/bash
# Publish the qualified GApps user build staged by release.sh and update the OTA feed.
#
#   SF_USER=<sourceforge user> tools/build_server/publish_release.sh
#
# Needs: ssh host "scout-build" (the build server), the SourceForge key at
# ~/.ssh/scout_sourceforge_release (+ known_hosts), and a clone of motorola-scout/ota at
# $OTA_REPO. The key never leaves this machine: it is lent to the server through a
# forwarded ssh-agent for the one sftp connection. ControlPath=none matters: a reused
# multiplexed connection silently drops agent forwarding.
set -o pipefail
SF_USER=${SF_USER:?set SF_USER to the SourceForge account}
SF_PROJECT=${SF_PROJECT:-lineageos-scout}
OTA_REPO=${OTA_REPO:-$HOME/Projects/motorola_scout_ota}
KEY=${SF_KEY:-$HOME/.ssh/scout_sourceforge_release}
LOG=${LOG:-$HOME/scout_release.log}; exec >>"$LOG" 2>&1

Z=$(ssh scout-build 'cd ~/release/gapps && sha256sum -c SHA256SUMS >/dev/null || exit 1
  set -- lineage-24.0-*-UNOFFICIAL-scout.zip
  [ "$#" = 1 ] && [ -f "$1" ] || exit 1
  metadata=$(unzip -p "$1" META-INF/com/android/metadata) || exit 1
  printf "%s\n" "$metadata" | grep -Eq "^post-build=[^[:space:]]*:user/release-keys$" || exit 1
  printf "%s/%s\n" "$PWD" "$1"') || { echo "No validated staged Scout user OTA"; exit 1; }
echo "zip=$Z"
F=$(basename "$Z"); DIR=$(date +%Y%m%d); OUT=$(dirname "$Z")
eval "$(ssh-agent -s)" >/dev/null; ssh-add -q "$KEY"
scp -q "${KEY%/*}/scout_sourceforge_known_hosts" scout-build:.ssh/sf_known_hosts
ssh -A -o ControlPath=none -o ControlMaster=no scout-build "sudo touch /var/lib/scout-keepalive; cd $OUT && printf -- '-mkdir /home/frs/project/$SF_PROJECT/%s\nput %s /home/frs/project/$SF_PROJECT/%s/\nput boot.img /home/frs/project/$SF_PROJECT/%s/\nput init_boot.img /home/frs/project/$SF_PROJECT/%s/\nput vendor_boot.img /home/frs/project/$SF_PROJECT/%s/\nput dtbo.img /home/frs/project/$SF_PROJECT/%s/\nput vbmeta.img /home/frs/project/$SF_PROJECT/%s/\nput SHA256SUMS /home/frs/project/$SF_PROJECT/%s/\n' $DIR $F $DIR $DIR $DIR $DIR $DIR $DIR $DIR | sftp -b - -o UserKnownHostsFile=~/.ssh/sf_known_hosts $SF_USER@frs.sourceforge.net"
rc=$?; echo "upload exit=$rc"; ssh-agent -k >/dev/null
[ $rc = 0 ] || exit 1

# Feed entry is computed on the server (it has the zip), committed here.
scp -q "$OTA_REPO/add_release.py" "$OTA_REPO/scout.json" scout-build:/tmp/
ssh scout-build "cd /tmp && python3 add_release.py $Z $DIR" && scp -q scout-build:/tmp/scout.json "$OTA_REPO/scout.json" &&
  (cd "$OTA_REPO" && git add scout.json && git commit -q -m "Add $F" && git push -q && echo "feed updated")
echo "== $(date -u +%FT%TZ) DONE"
