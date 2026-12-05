# Upstreaming the generic fixes

[BUGS.md](BUGS.md) marks which fixes are generic. LineageOS and AOSP take changes only through Gerrit,
submitted from the author's own account, so this page is a checklist for doing that by hand.

## Before submitting any change

1. **Rebase on the current upstream branch** (`lineage-24.0` for LineageOS, `main` for AOSP) and build it.
2. **Commit message:** one subject line, a body that explains the bug without scout-only context, and a
   `Change-Id:` line (install Gerrit's `commit-msg` hook, then `git commit --amend --no-edit`).
3. **Trailers:** our commits carry `Co-Authored-By:` lines naming AI tools. Check the project's current
   contribution policy on AI-assisted changes and edit the trailers to match before uploading.
4. **Device names:** say "devices whose HAL does X" rather than "scout"; keep any opt-in property generic.
5. **Test note:** say how it was verified (device, build, steps).

## LineageOS (review.lineageos.org)

One-time setup: sign in at https://review.lineageos.org, add your SSH key, set your username.

```sh
git clone https://github.com/LineageOS/<repo> && cd <repo> && git checkout lineage-24.0
scp -p -P 29418 <user>@review.lineageos.org:hooks/commit-msg .git/hooks/
git am <path-to>/patches/lineage-24.0/<project>/<patch>
git commit --amend            # edit message/trailers, Change-Id gets added
git push ssh://<user>@review.lineageos.org:29418/LineageOS/<repo> HEAD:refs/for/lineage-24.0
```

| BUGS.md | Repo | Patch | Ready? |
|---|---|---|---|
| 1 | android_packages_apps_Launcher3 | `packages_apps_Launcher3/0001` | needs Change-Id |
| 2 | android_hardware_mediatek | `hardware_mediatek/0001` | yes |
| 3 | android_hardware_mediatek | `hardware_mediatek/0002` | trailer review |
| 4 | android_hardware_google_pixel | `hardware_google_pixel/0001` | trailer review |
| 5 | android_hardware_motorola | `hardware_motorola/0001` | needs Change-Id |
| 6 | android_lineage-sdk | `lineage-sdk/0001` | consider splitting the boot lookup fix from the doze reapply |
| 7 | android_frameworks_base | `frameworks_base/0003` | yes |

## AOSP (android-review.googlesource.com)

One-time setup: sign Google's individual Contributor License Agreement, create a Gerrit HTTP password,
and use `repo upload` or push to `refs/for/main`. AOSP reviews against `main`; Android 17 code may
already have changed there, so reproduce on `main` first.

| BUGS.md | Project | Patch | Ready? |
|---|---|---|---|
| 8 | platform/frameworks/base | `frameworks_base/0006` | needs a full commit message |
| 9 | platform/packages/modules/Bluetooth | `packages_modules_Bluetooth/0001` | needs Change-Id, test note |
| 10 | platform/frameworks/av | `frameworks_av/0008` | needs Change-Id |
| 11 | platform/frameworks/av | `frameworks_av/0012` | trailer review |

## GitHub

Owly ([t4t5/owly](https://github.com/t4t5/owly)) takes pull requests from our fork
`motorola-scout/owly`. Its Android port commits are features rather than bug fixes, so open a
discussion or issue upstream before sending them.

MediaTek/Motorola driver sources are code drops with no contribution channel; our changes live in
`motorola-scout/android_kernel_modules_wlan_core_gen4m`.
