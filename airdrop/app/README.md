# Scout Drop app (integration in progress)

Framework-only Android app for the Scout Drop daemon. Build the debug APK with `./build.sh` using a local JDK and Android SDK (`ANDROID_SDK_ROOT` or `~/Android/Sdk`). The job directory receives `out/ScoutDrop.apk` and a local debug signing key. Neither belongs in the public repository. `Android.bp` provides a platform-signed system_ext priv-app module.

The socket protocol and staging interface are still being integrated with the daemon. The developer screen (tap the version seven times) can select the existing rooted-phone `owly_ctl.sh` fallback. The debug build is not signed with the ROM key and cannot update a differently signed system app. This is experimental and not release-ready.
