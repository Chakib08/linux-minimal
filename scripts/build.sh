#!/bin/bash
set -euo pipefail

source "${CI_PROJECT_DIR}/${SCRIPTS_NAME}/utils.sh"

# ----------------------------
# Check dependencies
# ----------------------------
REQUIRED_CMDS="git make gcc cpio dd mkfs.fat syslinux mount umount sed find"
for cmd in $REQUIRED_CMDS; do
    if ! command -v "$cmd" &>/dev/null; then
        log_error "$cmd is required but not installed. Aborting."
        exit 1
    fi
done

if ! command -v mcopy &>/dev/null; then
    log_warn "mcopy (mtools) not found. Falling back to mount method."
fi

# ----------------------------
# Sync sources
# ----------------------------
sync_src() {
    log_info "Syncing sources..."

    if [ ! -d "$LINUX_SRC" ]; then
        log_info "Cloning Linux..."
        git clone --depth 1 https://github.com/torvalds/linux.git "$LINUX_SRC"
    fi

    if [ ! -d "$BUSYBOX_SRC" ]; then
        log_info "Cloning BusyBox..."
        git clone --depth 1 https://git.busybox.net/busybox "$BUSYBOX_SRC"
    fi
}

# ----------------------------
# Build kernel
# ----------------------------
build_linux() {
    log_info "Building Linux kernel..."

    cd "$LINUX_SRC"

    make defconfig
    make -j"$(nproc)"

    if [ ! -f arch/x86/boot/bzImage ]; then
        log_error "Kernel build failed"
        exit 1
    fi
}

# ----------------------------
# Build BusyBox
# ----------------------------
build_busybox() {
    log_info "Building BusyBox..."

    cd "$BUSYBOX_SRC"

    make defconfig

    # static binary for initramfs
    sed -i 's/# CONFIG_STATIC is not set/CONFIG_STATIC=y/' .config || true

    make -j"$(nproc)"

    if [ ! -x "$BUSYBOX_SRC/busybox" ]; then
        log_error "BusyBox build failed"
        exit 1
    fi
}

# ----------------------------
# Initramfs creation
# ----------------------------
do_initramfs() {
    log_info "Creating initramfs..."

    rm -rf "$INITRAMFS"
    mkdir -p "$INITRAMFS"

    cd "$BUSYBOX_SRC"
    make CONFIG_PREFIX="$INITRAMFS" install

    cd "$INITRAMFS"

    # essential dirs
    mkdir -p dev proc sys etc

    # device nodes
    if [ ! -e dev/console ]; then
        sudo mknod -m 622 dev/console c 5 1 2>/dev/null || true
    fi
    if [ ! -e dev/null ]; then
        sudo mknod -m 666 dev/null c 1 3 2>/dev/null || true
    fi

    # ----------------------------
    # PID1 INIT (FIXED)
    # ----------------------------
    cat > init << 'EOF'
#!/bin/sh

mount -t proc proc /proc
mount -t sysfs sysfs /sys
mount -t devtmpfs devtmpfs /dev 2>/dev/null || true

echo "[init] minimal system booted"

while true; do
    /bin/sh
    echo "[init] shell exited, restarting..."
done
EOF

    chmod +x init

    rm -f linuxrc

    # proper cpio creation
    find . -print0 | cpio --null -ov --format=newc > "$BOOTABLE_DIR/init.cpio"
}

# ----------------------------
# Bootable image
# ----------------------------
make_bootable_img() {
    log_info "Creating FAT boot image..."

    cd "$BOOTABLE_DIR"

    dd if=/dev/zero of=boot.img bs=1M count=64
    mkfs.fat boot.img

    syslinux boot.img || true

    mkdir -p mnt


    # Create syslinux.cfg for bootloader
    cat > "$BOOTABLE_DIR/syslinux.cfg" <<EOF
DEFAULT linux
LABEL linux
    KERNEL bzImage
    INITRD init.cpio
    APPEND init=/init console=ttyS0
EOF

    if command -v mcopy &>/dev/null; then
        mcopy -i boot.img bzImage ::bzImage
        mcopy -i boot.img init.cpio ::init.cpio
        mcopy -i boot.img syslinux.cfg ::syslinux.cfg
    else
        mount -o loop boot.img mnt
        cp bzImage init.cpio syslinux.cfg mnt/
        umount mnt
    fi

    log_info "Boot image created: boot.img"
}

# ----------------------------
# Build pipeline
# ----------------------------
build() {
    log_info "Starting build..."

    sync_src
    build_linux
    build_busybox
    mkdir -p "$BOOTABLE_DIR"
    cp "$LINUX_SRC/arch/x86/boot/bzImage" "$BOOTABLE_DIR/"

    do_initramfs
    make_bootable_img

    log_info "Build completed successfully."
}

main() {
    build
}

main "$@"