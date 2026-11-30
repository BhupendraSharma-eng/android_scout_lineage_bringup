#!/bin/bash
# Resume an interrupted build after a spot stop/start.
last=$(tail -1 ~/scout_build/BUILD_STATUS 2>/dev/null)
case "$last" in
  *"fixbuild started"*)
    tmux new-session -d -s build "bash ~/scout_build/fixbuild.sh > ~/scout_build/fixbuild.log 2>&1" ;;
  *"release"*"started"*)
    tmux new-session -d -s build "bash ~/scout_build/release.sh > ~/scout_build/release.log 2>&1" ;;
esac
