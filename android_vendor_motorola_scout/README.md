# vendor/motorola/scout

This directory is **generated**, not hand-written. It used to hold hand-made makefiles
(`scout-vendor-blobs.mk` etc.); on the `lineage-24.0` branch they are produced by
LineageOS extract-utils from `device/motorola/scout/proprietary-files.txt`:

```bash
cd device/motorola/scout
./extract-files.py <dump-dir>   # writes vendor/motorola/scout (Android.bp, *.mk, proprietary/, radio/)
```

The output contains Motorola/MediaTek proprietary binaries and must not be committed or published.
