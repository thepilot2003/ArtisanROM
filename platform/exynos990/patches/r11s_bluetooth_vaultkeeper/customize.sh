SKIPUNZIP=1

# Persist the selected coherent stack across apply_modules.sh invocations.
# Device patches run before ROM patches, so CIDManager consumes this marker
# later and makes this module authoritative for the final system files.
if [[ "$SOURCE_PLATFORM_SDK_VERSION" -ge 37 ]]; then
    LOG "- Keeping source Android 17+ Bluetooth APEX and using isolated VaultKeeper HIDL 2.0 bridge"
    rm -f "$WORK_DIR/configs/vaultkeeper_system_stack.path"
    ADD_TO_WORK_DIR "$SOURCE_FIRMWARE" "system" "system/apex/com.android.bt.apex" \
        0 0 644 "u:object_r:system_file:s0" || return 1
    ADD_TO_WORK_DIR "$SOURCE_FIRMWARE" "system" "system/lib64/libbt-iopdb.so" \
        0 0 644 "u:object_r:system_lib_file:s0" || return 1
    ADD_TO_WORK_DIR "$SOURCE_FIRMWARE" "system" "system/lib64/libbt-iopdb_mod.so" \
        0 0 644 "u:object_r:system_lib_file:s0" || return 1
    ADD_TO_WORK_DIR "$SOURCE_FIRMWARE" "system" "system/lib64/libvkmanager.so" \
        0 0 644 "u:object_r:system_lib_file:s0" || return 1
    ADD_TO_WORK_DIR "$SOURCE_FIRMWARE" "system" "system/lib64/libvkjni.so" \
        0 0 644 "u:object_r:system_lib_file:s0" || return 1
    return 0
fi

ADD_TO_WORK_DIR "$MODPATH" "system" "." 0 0 755 "u:object_r:system_file:s0" || return 1

mkdir -p "$WORK_DIR/configs"
printf '%s\n' "$MODPATH" > "$WORK_DIR/configs/vaultkeeper_system_stack.path"
