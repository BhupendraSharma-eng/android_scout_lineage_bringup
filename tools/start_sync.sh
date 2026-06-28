#!/bin/bash
# Path: /Users/bhupendrasharma/.gemini/antigravity/scratch/scout_analysis/start_sync.sh
set -e
export PATH=~/bin:$PATH

echo 'Creating lineage sync directories...'
mkdir -p ~/android/lineage
cd ~/android/lineage

echo 'Initializing LineageOS 23.0 repo...'
repo init -u https://github.com/LineageOS/android.git -b lineage-23.2 --depth=1 --git-lfs --quiet

echo 'Importing custom scout.xml manifest...'
mkdir -p .repo/local_manifests
cp ~/scout_build/local_files/scout.xml .repo/local_manifests/

echo 'Launching background repo sync...'
nohup repo sync -c -j8 --force-sync --no-clone-bundle --no-tags > ~/scout_build/repo_sync.log 2>&1 &
echo 'Sync process started in the background!'
