#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
sdk=${ANDROID_SDK_ROOT:-$HOME/Android/Sdk}
platform="$sdk/platforms/android-37.2/android.jar"
[[ -f "$platform" ]] || platform="$sdk/platforms/android-36/android.jar"
tools="$sdk/build-tools/37.0.0"
[[ -x "$tools/aapt2" ]] || tools="$sdk/build-tools/36.0.0"
job="$(cd ../../.. && pwd)"
work="$job/out/app-build"
mkdir -p "$work/classes" "$job/out"
"$tools/aapt2" link -I "$platform" --manifest AndroidManifest.xml --min-sdk-version 29 --target-sdk-version 32 -o "$work/base.apk"
find src -name '*.java' -print > "$work/sources"
javac -source 8 -target 8 -classpath "$platform" -d "$work/classes" @"$work/sources"
jar cf "$work/classes.jar" -C "$work/classes" .
"$tools/d8" --min-api 29 --lib "$platform" --output "$work" "$work/classes.jar"
cp "$work/base.apk" "$work/unsigned.apk"
(cd "$work" && zip -q unsigned.apk classes.dex)
"$tools/zipalign" -f 4 "$work/unsigned.apk" "$work/aligned.apk"
key="$job/debug-scoutdrop.keystore"
if [[ ! -f "$key" ]]; then keytool -genkeypair -keystore "$key" -storepass android -keypass android -alias scoutdrop -dname 'CN=Scout Drop Debug' -keyalg RSA -validity 10000; fi
"$tools/apksigner" sign --ks "$key" --ks-key-alias scoutdrop --ks-pass pass:android --key-pass pass:android --out "$job/out/ScoutDrop.apk" "$work/aligned.apk"
"$tools/apksigner" verify "$job/out/ScoutDrop.apk"
echo "Built $job/out/ScoutDrop.apk"
