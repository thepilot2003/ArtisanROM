# [
EXTREMEKRNL_REPO="https://github.com/Android-Artisan/android_kernel_samsung_exynos990"

BUILD_KERNEL()
{
    local PARENT=$(pwd)
    
    # Ensure we are in the correct directory
    cd "$KERNEL_TMP_DIR" || ABORT "BUILD_KERNEL: Cannot find $KERNEL_TMP_DIR"

    LOG "- Running build for ${TARGET_CODENAME}"
    EVAL "./build.sh -m ${TARGET_CODENAME} -k y -r n"

    # Fixup for LTE devices
    LOG "- Running build for ${TARGET_CODENAME}lte"
    EVAL "./build.sh -m ${TARGET_CODENAME}lte -k n -r n -d y"

    cd "$PARENT"
}

SAFE_PULL_CHANGES()
{
    set -eo pipefail
    local PARENT=$(pwd)

    cd "$KERNEL_TMP_DIR" || ABORT "SAFE_PULL: Directory missing"
    EVAL "git fetch origin"

    LOCAL=$(git rev-parse @)
    REMOTE=$(git rev-parse origin/main)
    BASE=$(git merge-base @ origin/main)

    if [[ "$LOCAL" == "$REMOTE" ]]; then
        LOG "- Local branch is up-to-date."
    elif [[ "$LOCAL" == "$BASE" ]]; then
        LOG "- Fast-forwarding."
        EVAL "git pull --ff-only"
    else
        LOGW "- Local branch diverged or ahead. Resetting to remote."
        git reset --hard origin/main
    fi

    cd "$PARENT"
}

APPLY_PATCH_ONCE()
{
    local REPO="$1" PATCH="$2" LABEL="$3"

    [[ -f "$PATCH" ]] || ABORT "$LABEL: patch missing at $PATCH"

    if git -C "$REPO" apply --check "$PATCH" >/dev/null 2>&1; then
        LOG "- Applying $LABEL"
        git -C "$REPO" apply "$PATCH" || ABORT "$LABEL: git apply failed"
    elif git -C "$REPO" apply --reverse --check "$PATCH" >/dev/null 2>&1; then
        LOG "- $LABEL already applied"
    else
        ABORT "$LABEL: does not apply to $REPO"
    fi
}

APPLY_SEPOLICY_FIX()
{
    local PATCH_DIR="$(pwd)/platform/exynos990/patches/artisankrnl"

    # KernelSU-Next is an external submodule, so its half of the fix (the
    # policy_rwlock write-side deadlock and the skipped AVC cache flush) lives
    # in the ROM tree and is re-applied every build: `git reset --hard
    # FETCH_HEAD` on the superproject does not touch the submodule working
    # tree. The kernel-side half (security/selinux) is committed to the kernel
    # source itself, so it needs no patch here.
    APPLY_PATCH_ONCE "$KERNEL_TMP_DIR/KernelSU-Next" "$PATCH_DIR/kernelsu-sepolicy-fix.patch" "kernelsu-sepolicy-fix.patch"
}

ENSURE_KERNEL_TOOLCHAIN()
{
    local CLANG_DIR="$KERNEL_TMP_DIR/toolchain/clang_14"
    local CLANG_URL="https://android.googlesource.com/platform/prebuilts/clang/host/linux-x86/+archive/refs/tags/android-13.0.0_r13/clang-r450784d.tar.gz"
    local CLANG_REPO="https://android.googlesource.com/platform/prebuilts/clang/host/linux-x86"

    if [[ -x "$CLANG_DIR/bin/clang-14" ]] && [[ -x "$CLANG_DIR/bin/clang.real" ]] && \
       "$CLANG_DIR/bin/clang-14" --version >/dev/null 2>&1; then
        return 0
    fi

    LOG "- Ensuring valid Clang 14 toolchain in $CLANG_DIR..."
    local TMP_TGZ="/tmp/clang-r450784d_$$.tar.gz"
    local OK=false

    for attempt in 1 2; do
        rm -rf -- "$CLANG_DIR" "$TMP_TGZ"
        mkdir -p -- "$CLANG_DIR"
        if curl -fSL --retry 3 --retry-delay 5 -o "$TMP_TGZ" "$CLANG_URL" && \
           gzip -t "$TMP_TGZ" && \
           tar -xzf "$TMP_TGZ" -C "$CLANG_DIR" && \
           "$CLANG_DIR/bin/clang-14" --version >/dev/null 2>&1; then
            OK=true
            break
        fi
        LOGW "- Clang tarball download/extract attempt $attempt failed; retrying..."
        sleep 5
    done
    rm -f -- "$TMP_TGZ"

    if ! $OK; then
        LOGW "- Falling back to sparse git checkout for clang-r450784d..."
        local TMP_GIT="/tmp/clang_sparse_$$"
        rm -rf -- "$CLANG_DIR" "$TMP_GIT"
        if git clone --depth=1 --filter=blob:none --sparse --branch android-13.0.0_r13 "$CLANG_REPO" "$TMP_GIT" && \
           git -C "$TMP_GIT" sparse-checkout set clang-r450784d && \
           mkdir -p -- "$(dirname "$CLANG_DIR")" && \
           mv "$TMP_GIT/clang-r450784d" "$CLANG_DIR" && \
           "$CLANG_DIR/bin/clang-14" --version >/dev/null 2>&1; then
            OK=true
        fi
        rm -rf -- "$TMP_GIT"
    fi

    $OK || ABORT "Failed to fetch valid Clang 14 toolchain"
}

REPLACE_KERNEL_BINARIES()
{
    # 1. Define the directory name based on your requirement
    # Using 'out' as the parent folder
    KERNEL_TMP_DIR="out/kernel_tmp-${TARGET_PLATFORM}"

    # 2. Check if the directory is missing
    if [[ ! -d "$KERNEL_TMP_DIR" ]]; then
        LOG "- Kernel directory missing. Cloning into $KERNEL_TMP_DIR..."
        # Ensure 'out' exists before cloning
        mkdir -p -- "out"
        local CLONE_OK=false
        for attempt in 1 2 3; do
            if EVAL "git clone --branch bpf111 --single-branch --recurse-submodules \"$EXTREMEKRNL_REPO\" \"$KERNEL_TMP_DIR\""; then
                CLONE_OK=true
                break
            fi
            LOGW "- Kernel clone attempt $attempt failed; cleaning up and retrying..."
            rm -rf -- "$KERNEL_TMP_DIR"
            sleep 10
        done
        $CLONE_OK || ABORT "Clone failed"
    fi

    # 3. Repository Sync
    if [[ -d "$KERNEL_TMP_DIR/.git" ]]; then
        cd "$KERNEL_TMP_DIR" || exit
        LOG "- Syncing source code..."
        git fetch --all
        git reset --hard FETCH_HEAD
        cd - > /dev/null || exit
    else
        ABORT "Directory exists but is not a git repo: $KERNEL_TMP_DIR"
    fi

    # 4. Apply the selinux/KSU fixes (must run after the reset above)
    APPLY_SEPOLICY_FIX

    # 5. Reuse cached kernel images when commit + KSU patch + target match
    local KERNEL_HEAD KSU_PATCH_HASH KERNEL_CACHE_DIR NEED_LTE_DTBO=false
    KERNEL_HEAD="$(git -C "$KERNEL_TMP_DIR" rev-parse HEAD)"
    KSU_PATCH_HASH="$(sha256sum "$SRC_DIR/platform/exynos990/patches/artisankrnl/kernelsu-sepolicy-fix.patch" | cut -d ' ' -f 1)"
    KERNEL_CACHE_DIR="$KERNEL_TMP_DIR/cache/${TARGET_CODENAME}/${KERNEL_HEAD}_${KSU_PATCH_HASH:0:12}"
    if [[ "$TARGET_CODENAME" != "r8s" ]] && [[ "$TARGET_CODENAME" != "z3s" ]]; then
        NEED_LTE_DTBO=true
    fi

    [[ ! -d "$WORK_DIR/kernel" ]] && mkdir -p -- "$WORK_DIR/kernel"

    if [[ -f "$KERNEL_CACHE_DIR/.ready" ]] && \
       [[ -f "$KERNEL_CACHE_DIR/boot.img" ]] && \
       [[ -f "$KERNEL_CACHE_DIR/dtbo.img" ]] && \
       ( ! $NEED_LTE_DTBO || [[ -f "$KERNEL_CACHE_DIR/dtbo_lte.img" ]] ); then
        LOG "- Reusing cached kernel images (${KERNEL_HEAD:0:12})"
        cp -a "$KERNEL_CACHE_DIR/boot.img" "$WORK_DIR/kernel/boot.img"
        cp -a "$KERNEL_CACHE_DIR/dtbo.img" "$WORK_DIR/kernel/dtbo.img"
        if $NEED_LTE_DTBO; then
            cp -a "$KERNEL_CACHE_DIR/dtbo_lte.img" "$WORK_DIR/kernel/dtbo_lte.img"
        fi
        return 0
    fi

    # 6. Pre-fetch & verify Clang 14 toolchain (avoids broken unverified tarballs in build.sh)
    ENSURE_KERNEL_TOOLCHAIN

    # 7. Execute Build
    LOG "- Starting kernel build process."
    BUILD_KERNEL

    # 8. Artifact & Cache Management
    rm -rf -- "$KERNEL_CACHE_DIR"
    mkdir -p -- "$KERNEL_CACHE_DIR"

    for i in "boot" "dtbo"; do
        local SRC="$KERNEL_TMP_DIR/build/out/$TARGET_CODENAME/$i.img"
        if [[ -f "$SRC" ]]; then
            rm -f "$WORK_DIR/kernel/$i.img"
            cp -a "$SRC" "$KERNEL_CACHE_DIR/$i.img"
            mv -f "$SRC" "$WORK_DIR/kernel/$i.img"
        else
            LOGW "Artifact $i.img not found at $SRC"
        fi
    done

    # LTE Artifacts
    if $NEED_LTE_DTBO; then
        local LTE_SRC="$KERNEL_TMP_DIR/build/out/${TARGET_CODENAME}lte/dtbo.img"
        if [[ -f "$LTE_SRC" ]]; then
            cp -a "$LTE_SRC" "$KERNEL_CACHE_DIR/dtbo_lte.img"
            mv -f "$LTE_SRC" "$WORK_DIR/kernel/dtbo_lte.img"
        fi
    fi

    if [[ -f "$WORK_DIR/kernel/boot.img" ]] && [[ -f "$WORK_DIR/kernel/dtbo.img" ]] && \
       ( ! $NEED_LTE_DTBO || [[ -f "$WORK_DIR/kernel/dtbo_lte.img" ]] ); then
        touch "$KERNEL_CACHE_DIR/.ready"
    fi
}
# ]

REPLACE_KERNEL_BINARIES
