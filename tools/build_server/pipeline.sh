#!/bin/bash
# re-extract -> verify (unify + m nothing) -> full build
sudo touch /var/lib/scout-keepalive
echo "$(date -u +%FT%TZ) pipeline: re-extract + verify" >> ~/scout_build/BUILD_STATUS
bash ~/scout_build/reextract.sh > ~/scout_build/conflicts.log 2>&1
if grep -q "SOONG OK" ~/scout_build/conflicts.log; then
  echo "$(date -u +%FT%TZ) pipeline: verify OK, starting build" >> ~/scout_build/BUILD_STATUS
  exec bash ~/scout_build/images.sh > ~/scout_build/build.log 2>&1
else
  echo "$(date -u +%FT%TZ) pipeline: VERIFY FAILED (see conflicts.log)" >> ~/scout_build/BUILD_STATUS
fi
