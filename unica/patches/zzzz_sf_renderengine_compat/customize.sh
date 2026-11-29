#!/usr/bin/env bash
# Copyright (c) 2026 At30c
# SPDX-License-Identifier: GPL-3.0-or-later

SKIPUNZIP=1

# The Android 16 SurfaceFlinger binary pairs an AOSP RenderEngine (Skia/Ganesh
# on top of the stock Exynos 990 Mali/EGL driver) with vendor gralloc buffers.
# When a video decoder (AV1 via Dav1d in Instagram/TikTok) hands SurfaceFlinger
# a 10-bit HDR YCBCR_P010 (format 0x36) AHardwareBuffer, the vendor EGL image
# creation fails with EGL_BAD_ALLOC. GaneshBackendTexture then ends up invalid
# and its constructor treats that as unrecoverable:
#
#   LOG_ALWAYS_FATAL("Failed to create a valid texture. ...")
#
# __android_log_assert() calls abort(), so the SIGABRT in the RenderEngine
# thread takes SurfaceFlinger down and the platform recovers with a soft reboot.
#
# Redirect the three texture validation branches (isValid / width / height)
# from the LOG_ALWAYS_FATAL block to the constructor epilogue. The invalid
# texture is then returned to the caller, which already handles the
# !isValid() case, instead of killing the process.

SF="$WORK_DIR/system/system/bin/surfaceflinger"

if [ ! -f "$SF" ]; then
    LOG "- SurfaceFlinger binary not found; skipping RenderEngine P010 compatibility patch"
    return 0
fi

# <from> <to> for each known Android 16 SurfaceFlinger build. The first pattern
# matches e2sxxx/b0sxxx/r9sxxx, the second b0qxxx/r9qxxx.
SF_PATCHES="
410300542403003405030034 2102005404020034e5010034
810200546402003445020034 610100544401003425010034
"

SF_PATCHED=false
while read -r SF_FROM SF_TO; do
    [ "$SF_FROM" ] || continue

    if xxd -p -c 0 "$SF" | grep -q "$SF_FROM"; then
        LOG "- Letting SurfaceFlinger RenderEngine reject un-importable video textures"
        HEX_PATCH "$SF" "$SF_FROM" "$SF_TO" || return 1
        SF_PATCHED=true
    fi
done <<< "$SF_PATCHES"

if ! $SF_PATCHED; then
    LOG "- SurfaceFlinger is not a known Android 16 build; skipping RenderEngine P010 compatibility patch"
fi

# Android 17 libui gates Gralloc 2/3 mapper fallback behind
# android_get_device_api_level() <= 35 (which resolves to ro.build.version.sdk=37)
# and com_android_graphics_libui_flags_require_gralloc4_or_newer() == true.
# Allow Gralloc 2/3 fallback when no Gralloc 4/5 mapper is present.
LIBUI64="$WORK_DIR/system/system/lib64/libui.so"
if [ -f "$LIBUI64" ] && [[ "${TARGET_BOARD_API_LEVEL:-30}" -le 35 ]]; then
    LIBUI_PATCHES="
8fbc00941f8c0071ac03005400028052 8fbc00941f8c00711f2003d500028052
fdb800941f8c0071ac05005400028052 fdb800941f8c00711f2003d500028052
9e2400941f8c00716c000054f0a1ff97 9e2400941f8c00711f2003d5f0a1ff97
5f2403d520008052c0035fd65f2403d501018052 5f2403d500008052c0035fd65f2403d501018052
"
    LIBUI_HEX="$(xxd -p -c 0 "$LIBUI64")"
    while read -r UI_FROM UI_TO; do
        [ "$UI_FROM" ] || continue
        if grep -q "$UI_FROM" <<< "$LIBUI_HEX"; then
            LOG "- Allowing Gralloc 2/3 fallback in libui.so"
            HEX_PATCH "$LIBUI64" "$UI_FROM" "$UI_TO" || return 1
        fi
    done <<< "$LIBUI_PATCHES"
fi

unset SF SF_PATCHES SF_FROM SF_TO SF_PATCHED LIBUI64 LIBUI_PATCHES LIBUI_HEX UI_FROM UI_TO

return 0
