#!/bin/bash
# Build the release on the build server, upload it to SourceForge straight from the
# server, and add it to the Updater feed (github.com/motorola-scout/ota).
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

echo "== $(date -u +%FT%TZ) fixbuild"
ssh scout-build 'sudo touch /var/lib/scout-keepalive; bash ~/scout_build/fixbuild.sh'; echo "fixbuild exit=$?"
Z=$(ssh scout-build 'ls -t ~/android/lineage/out/target/product/scout/lineage-24.0-*-UNOFFICIAL-scout.zip | head -1')
echo "zip=$Z"; [ -n "$Z" ] || { echo "no zip built; stopping"; exit 1; }
# Keep target-files of every release: they are the base for incremental OTAs.
ssh scout-build "mkdir -p ~/ota_bases && cd ~/android/lineage/out/target/product/scout/obj/PACKAGING/target_files_intermediates/lineage_scout-target_files && zip -qr -1 ~/ota_bases/target_files-\$(basename $Z .zip).zip ."

F=$(basename "$Z"); DIR=$(date +%Y%m%d); OUT=$(dirname "$Z")
eval "$(ssh-agent -s)" >/dev/null; ssh-add -q "$KEY"
scp -q "${KEY%/*}/scout_sourceforge_known_hosts" scout-build:.ssh/sf_known_hosts
ssh scout-build "cd $OUT && sha256sum $F > SHA256SUMS"
ssh -A -o ControlPath=none -o ControlMaster=no scout-build "sudo touch /var/lib/scout-keepalive; cd $OUT && printf -- '-mkdir /home/frs/project/$SF_PROJECT/%s\nput %s /home/frs/project/$SF_PROJECT/%s/\nput SHA256SUMS /home/frs/project/$SF_PROJECT/%s/\n' $DIR $F $DIR $DIR | sftp -b - -o UserKnownHostsFile=~/.ssh/sf_known_hosts $SF_USER@frs.sourceforge.net"
rc=$?; echo "upload exit=$rc"; ssh-agent -k >/dev/null
[ $rc = 0 ] || exit 1

# Feed entry is computed on the server (it has the zip), committed here.
scp -q "$OTA_REPO/add_release.py" "$OTA_REPO/scout.json" scout-build:/tmp/
ssh scout-build "cd /tmp && python3 add_release.py $Z $DIR" && scp -q scout-build:/tmp/scout.json "$OTA_REPO/scout.json" &&
  (cd "$OTA_REPO" && git add scout.json && git commit -q -m "Add $F" && git push -q && echo "feed updated")
echo "== $(date -u +%FT%TZ) DONE"
