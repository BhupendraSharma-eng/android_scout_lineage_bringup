#!/bin/bash
while ps -eo args | grep -qE "^[^ ]*soong_ui"; do sleep 10; done
exec bash ~/scout_build/images.sh > ~/scout_build/build.log 2>&1
