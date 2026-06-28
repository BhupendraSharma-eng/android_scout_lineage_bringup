#!/bin/bash
# patch_vendor_available.sh — Add vendor_available: true to common AOSP deps missing vendor variants
set -e
LINEAGE="${HOME}/android/lineage"

patch_module() {
    local file="$1" module="$2"
    [ -f "$file" ] || return 0
    if grep -A3 "name: \"${module}\"" "$file" | grep -q vendor_available; then
        return 0
    fi
    sed -i "/name: \"${module}\",/a\\    vendor_available: true," "$file"
    echo "patched ${module} in ${file}"
}

patch_module "${LINEAGE}/external/google-highway/Android.bp" "libhwy"
patch_module "${LINEAGE}/external/skia/Android.bp" "libskia_skcms"
patch_module "${LINEAGE}/external/XMP-Toolkit-SDK/Android.bp" "xmp_toolkit_sdk"
patch_module "${LINEAGE}/external/libjxl/Android.bp" "libjxl_dec_sources" 2>/dev/null || true

# Broader set of libs commonly missing vendor variants on MTK bring-up
for spec in \
    "external/libjpeg-turbo/Android.bp:libjpeg" \
    "external/libpng/Android.bp:libpng" \
    "external/zlib/Android.bp:libz" \
    "external/expat/Android.bp:libexpat" \
    "external/freetype/Android.bp:libft2" \
    "external/brotli/Android.bp:libbrotli" \
    "external/brotli/Android.bp:libbrotlidec" \
    "external/brotli/Android.bp:libbrotlienc"; do
    file="${LINEAGE}/${spec%%:*}"
    mod="${spec##*:}"
    patch_module "$file" "$mod"
done

echo "=== vendor_available patches applied ==="
