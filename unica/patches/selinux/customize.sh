# UN1CA SELinux entries removal list
# - Append new type entries to the ENTRIES list
# - Add the EXACT type entry, DO NOT just add a common pattern (eg. "fabriccrypto", "fabriccrypto_exec" and NOT just "fabriccrypto")
# - DO NOT add the API version at the end of the entry (eg. "fabriccrypto" and NOT "fabriccrypto_30_0")
# - DO NOT add any parenthesis or statements (eg. "fabriccrypto" and NOT "expanttypeattribute ... (fabriccrypto)")
# - DO NOT add unnecessary types or remove the existing ones unless they aren't necessary anymore for all devices

# One UI 8.0 additions
ENTRIES+="
heatmap_default
heatmap_default_exec
"

DUPLICATES+="
init.svc.vendor.wvkprov_server_hal
"

# One UI 7.0 additions
ENTRIES+="
attiqi_app
attiqi_app_data_file
ker_app
kpp_app
kpp_data_file
"

# One UI 6.1.1 additions
ENTRIES+="
hal_dsms_default
hal_dsms_default_exec
proc_compaction_proactiveness
sbauth
sbauth_exec
"

# One UI 5.1.1 additions
ENTRIES+="
audiomirroring
audiomirroring_exec
audiomirroring_service
fabriccrypto
fabriccrypto_exec
fabriccrypto_data_file
hal_dsms_service
uwb_regulation_skip_prop
"

# [
GET_SYSTEM_EXT()
{
    if $TARGET_OS_BUILD_SYSTEM_EXT_PARTITION; then
        echo "system_ext"
    else
        echo "system/system/system_ext"
    fi
}

CIL_NAME="$(head -n 1 "$WORK_DIR/vendor/etc/selinux/plat_sepolicy_vers.txt")"
PATCHED=false
SYSTEM_EXT_DIR="$(GET_SYSTEM_EXT)"
TARGET_FW_PATH="$(cut -d "/" -f 1 -s <<< "$TARGET_FIRMWARE")_$(cut -d "/" -f 2 -s <<< "$TARGET_FIRMWARE")"
VENDOR_API_LIST="$(find "$WORK_DIR/$SYSTEM_EXT_DIR/etc/selinux/mapping" -type f -printf "%f\n" | \
                    sed '/.compat./d' | sed 's/.cil//' | sed 's/\./_/' | sort)"

# Newer One UI / Android donors (e.g. Android 17 / API 37+) drop legacy
# 30.0.cil vendor mappings required by Android 11/12 vendor images.
if [ ! -f "$WORK_DIR/system/system/etc/selinux/mapping/$CIL_NAME.cil" ]; then
    if [ ! -f "$FW_DIR/$TARGET_FW_PATH/system/system/etc/selinux/mapping/$CIL_NAME.cil" ]; then
        ABORT "Missing SELinux mapping $CIL_NAME.cil in both source and target firmware"
        return 1
    fi

    PATCHED=true
    LOG "- Adding missing $CIL_NAME SELinux mapping files from target firmware"

    ADD_TO_WORK_DIR "$TARGET_FIRMWARE" "system" \
        "system/etc/selinux/mapping/$CIL_NAME.cil" \
        0 0 644 "u:object_r:sepolicy_file:s0" || return 1

    SYSTEM_COMPAT_CIL="$WORK_DIR/system/system/etc/selinux/mapping/$CIL_NAME.compat.cil"
    {
        if [ -f "$FW_DIR/$TARGET_FW_PATH/system/system/etc/selinux/mapping/$CIL_NAME.compat.cil" ]; then
            cat "$FW_DIR/$TARGET_FW_PATH/system/system/etc/selinux/mapping/$CIL_NAME.compat.cil"
        fi
        for compat_src in \
            "$WORK_DIR/system/system/etc/selinux/mapping/31.0.compat.cil" \
            "$WORK_DIR/system/system/etc/selinux/mapping/32.0.compat.cil" \
            "$WORK_DIR/system/system/etc/selinux/mapping/33.0.compat.cil" \
            "$WORK_DIR/system/system/etc/selinux/mapping/34.0.compat.cil" \
            "$WORK_DIR/system/system/etc/selinux/mapping/202404.compat.cil"; do
            [ -f "$compat_src" ] && cat "$compat_src"
        done
    } | awk '!/^;;/ && NF && !seen[$0]++' > "$SYSTEM_COMPAT_CIL"
    SET_METADATA "system" "system/etc/selinux/mapping/$CIL_NAME.compat.cil" \
        0 0 644 "u:object_r:sepolicy_file:s0" || return 1

    if [ ! -f "$WORK_DIR/$SYSTEM_EXT_DIR/etc/selinux/mapping/$CIL_NAME.cil" ]; then
        if [ -f "$FW_DIR/$TARGET_FW_PATH/system/system/system_ext/etc/selinux/mapping/$CIL_NAME.cil" ] || \
           [ -f "$FW_DIR/$TARGET_FW_PATH/system_ext/etc/selinux/mapping/$CIL_NAME.cil" ] || \
           [ -f "$FW_DIR/$TARGET_FW_PATH/system/system_ext/etc/selinux/mapping/$CIL_NAME.cil" ]; then
            ADD_TO_WORK_DIR "$TARGET_FIRMWARE" "system_ext" \
                "etc/selinux/mapping/$CIL_NAME.cil" \
                0 0 644 "u:object_r:system_file:s0" || return 1
        else
            printf ';; This file can'\''t be empty\n' > "$WORK_DIR/$SYSTEM_EXT_DIR/etc/selinux/mapping/$CIL_NAME.cil"
            if $TARGET_OS_BUILD_SYSTEM_EXT_PARTITION; then
                SET_METADATA "system_ext" "etc/selinux/mapping/$CIL_NAME.cil" \
                    0 0 644 "u:object_r:system_file:s0" || return 1
            else
                SET_METADATA "system" "system/system_ext/etc/selinux/mapping/$CIL_NAME.cil" \
                    0 0 644 "u:object_r:system_file:s0" || return 1
            fi
        fi
    fi

    if [ ! -f "$WORK_DIR/$SYSTEM_EXT_DIR/etc/selinux/mapping/$CIL_NAME.compat.cil" ]; then
        if [ -f "$FW_DIR/$TARGET_FW_PATH/system/system/system_ext/etc/selinux/mapping/$CIL_NAME.compat.cil" ] || \
           [ -f "$FW_DIR/$TARGET_FW_PATH/system_ext/etc/selinux/mapping/$CIL_NAME.compat.cil" ] || \
           [ -f "$FW_DIR/$TARGET_FW_PATH/system/system_ext/etc/selinux/mapping/$CIL_NAME.compat.cil" ]; then
            ADD_TO_WORK_DIR "$TARGET_FIRMWARE" "system_ext" \
                "etc/selinux/mapping/$CIL_NAME.compat.cil" \
                0 0 644 "u:object_r:system_file:s0" || return 1
        else
            printf ';; This file can'\''t be empty\n' > "$WORK_DIR/$SYSTEM_EXT_DIR/etc/selinux/mapping/$CIL_NAME.compat.cil"
            if $TARGET_OS_BUILD_SYSTEM_EXT_PARTITION; then
                SET_METADATA "system_ext" "etc/selinux/mapping/$CIL_NAME.compat.cil" \
                    0 0 644 "u:object_r:system_file:s0" || return 1
            else
                SET_METADATA "system" "system/system_ext/etc/selinux/mapping/$CIL_NAME.compat.cil" \
                    0 0 644 "u:object_r:system_file:s0" || return 1
            fi
        fi
    fi

    if [ -d "$WORK_DIR/product/etc/selinux/mapping" ]; then
        if [ ! -f "$WORK_DIR/product/etc/selinux/mapping/$CIL_NAME.cil" ]; then
            printf ';; This file can'\''t be empty\n' > "$WORK_DIR/product/etc/selinux/mapping/$CIL_NAME.cil"
            SET_METADATA "product" "etc/selinux/mapping/$CIL_NAME.cil" \
                0 0 644 "u:object_r:system_file:s0" || return 1
        fi
        if [ ! -f "$WORK_DIR/product/etc/selinux/mapping/$CIL_NAME.compat.cil" ]; then
            printf ';; This file can'\''t be empty\n' > "$WORK_DIR/product/etc/selinux/mapping/$CIL_NAME.compat.cil"
            SET_METADATA "product" "etc/selinux/mapping/$CIL_NAME.compat.cil" \
                0 0 644 "u:object_r:system_file:s0" || return 1
        fi
    fi

    VENDOR_API_LIST="$(find "$WORK_DIR/$SYSTEM_EXT_DIR/etc/selinux/mapping" -type f -printf "%f\n" | \
                        sed '/.compat./d' | sed 's/.cil//' | sed 's/\./_/' | sort)"
fi

# Android 17+ plat_file_contexts drops /dev/ion, leaving vendor ION devices
# labeled as generic device instead of ion_device.
if { grep -qE '^/dev/ion[[:space:]]' "$WORK_DIR/vendor/ueventd.rc" 2>/dev/null || \
     grep -qE '^/dev/ion[[:space:]]' "$WORK_DIR/vendor/etc/ueventd.rc" 2>/dev/null; } && \
   grep -q -F "(type ion_device)" "$WORK_DIR/system/system/etc/selinux/plat_sepolicy.cil" && \
   ! grep -qE '^/dev/ion[[:space:]]' "$WORK_DIR/system/system/etc/selinux/plat_file_contexts" && \
   ! grep -qE '^/dev/ion[[:space:]]' "$WORK_DIR/vendor/etc/selinux/vendor_file_contexts"; then
    PATCHED=true
    LOG "- Restoring /dev/ion label in /system/system/etc/selinux/plat_file_contexts"
    EVAL "printf '%s\\n' '/dev/ion                u:object_r:ion_device:s0' >> \"$WORK_DIR/system/system/etc/selinux/plat_file_contexts\""
fi
unset SYSTEM_EXT_DIR SYSTEM_COMPAT_CIL TARGET_FW_PATH compat_src
# ]

for e in $ENTRIES; do
    if grep -q -F "($e)" "$WORK_DIR/$(GET_SYSTEM_EXT)/etc/selinux/mapping/$CIL_NAME.cil" || \
         grep -q -F "${e}_${CIL_NAME//./_}" "$WORK_DIR/$(GET_SYSTEM_EXT)/etc/selinux/mapping/$CIL_NAME.cil"; then
        # the problematic entry is currently present in system_ext, check if we need to remove it
        if ! grep -q -F "(type $e)" "$WORK_DIR/vendor/etc/selinux/plat_pub_versioned.cil"; then
            PATCHED=true
            # the problematic entry is not supported by the target device
            LOG "- \"$e\" SELinux entry not supported. Removing"
            sed -i "/($e)/d" "$WORK_DIR/$(GET_SYSTEM_EXT)/etc/selinux/mapping/$CIL_NAME.cil"
            for a in $VENDOR_API_LIST; do
                sed -i "/${e}_${a}/d" "$WORK_DIR/$(GET_SYSTEM_EXT)/etc/selinux/mapping/$CIL_NAME.cil"
            done
            if grep -q "genfscon.*$e" "$WORK_DIR/$(GET_SYSTEM_EXT)/etc/selinux/system_ext_sepolicy.cil"; then
                sed -i "/genfscon.*$e/d" "$WORK_DIR/$(GET_SYSTEM_EXT)/etc/selinux/system_ext_sepolicy.cil"
            fi
            if grep -q "genfscon.*$e" "$WORK_DIR/system/system/etc/selinux/plat_sepolicy.cil"; then
                sed -i "/genfscon.*$e/d" "$WORK_DIR/system/system/etc/selinux/plat_sepolicy.cil"
            fi
        fi
    fi
done

for e in $DUPLICATES; do
    if grep -q "^$e.*" "$WORK_DIR/$(GET_SYSTEM_EXT)/etc/selinux/system_ext_property_contexts"; then
        # the problematic entry is currently present in system_ext, check if we need to remove it
        if grep -q "^$e.*" "$WORK_DIR/vendor/etc/selinux/vendor_property_contexts"; then
            PATCHED=true
            # the problematic entry is found in target vendor
            LOG "- \"$e\" SELinux duplicate entry found. Removing"
            sed -i "s/^$e/#SEC_DUPLICATE: $e/g" "$WORK_DIR/vendor/etc/selinux/vendor_property_contexts"
        fi
    fi
done

if ! $PATCHED; then
    LOG "\033[0;33m! Nothing to do\033[0m"
fi

unset ENTRIES DUPLICATES CIL_NAME PATCHED VENDOR_API_LIST
unset -f GET_SYSTEM_EXT
