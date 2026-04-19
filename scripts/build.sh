#!/bin/bash
set -e

source ${CI_PROJECT_DIR}/${SCRIPTS_NAME}/utils.sh

# Check for required commands
for cmd in git make gcc cpio dd mkfs.fat syslinux mount umount sed; do
    if ! command -v $cmd &>/dev/null; then
        log_error "$cmd is required but not installed. Aborting."
        exit 1
    fi
done

# Check for mcopy (mtools) for CI-friendly image creation (optional, warn if missing)
if ! command -v mcopy &>/dev/null; then
    log_warn "mcopy (mtools) not found. FAT image creation may fail in CI environments."
fi

function sync_src()
{
    log_info "Syncing Linux and BusyBox sources..."
    if [ ! -d "$LINUX_SRC" ]; then
        log_info "Cloning Linux kernel..."
        git clone --depth 1 https://github.com/torvalds/linux.git "$LINUX_SRC"
    else
        log_warn "Linux source already exists at $LINUX_SRC, skipping clone."
    fi
    if [ ! -d "$BUSYBOX_SRC" ]; then
        log_info "Cloning BusyBox..."
        git clone --depth 1 https://git.busybox.net/busybox "$BUSYBOX_SRC"
    else
        log_warn "BusyBox source already exists at $BUSYBOX_SRC, skipping clone."
    fi
}

function build_linux()
{
    log_info "Building Linux kernel..."
    if [ ! -d "$LINUX_SRC" ]; then
        log_error "Linux source directory not found: $LINUX_SRC"
        exit 1
    fi
    cd $LINUX_SRC
    if [ ! -f Makefile ]; then
        log_error "Linux Makefile not found in $LINUX_SRC. Aborting."
        exit 1
    fi
    make defconfig
    make -j$(nproc)
    if [ ! -f arch/x86/boot/bzImage ]; then
        log_error "Kernel build failed: bzImage not found."
        exit 1
    fi
}

function build_busybox()
{
    log_info "Building BusyBox..."
    if [ ! -d "$BUSYBOX_SRC" ]; then
        log_error "BusyBox source directory not found: $BUSYBOX_SRC"
        exit 1
    fi
    cd $BUSYBOX_SRC
    make defconfig
    sed -i 's/# CONFIG_STATIC is not set/CONFIG_STATIC=y/' .config
    make -j$(nproc)
    if [ ! -x $BUSYBOX_SRC/busybox ]; then
        log_error "BusyBox build failed: busybox binary not found."
        exit 1
    fi
}

function do_initramfs()
{
    log_info "Creating initramfs..."
    mkdir -p $BOOTABLE_DIR
    mkdir -p $INITRAMFS
    cd $BUSYBOX_SRC
    make CONFIG_PREFIX=$INITRAMFS install
    cd $INITRAMFS
    # Create minimal device nodes
    mkdir -p dev proc sys
    if [ ! -e dev/console ]; then
        mknod -m 622 dev/console c 5 1
    fi
    if [ ! -e dev/null ]; then
        mknod -m 666 dev/null c 1 3
    fi
    # Write robust init script
    cat > init << 'EOF'
#!/bin/sh
mount -t proc none /proc
mount -t sysfs none /sys
echo "Welcome to your minimal Linux!"
while true; do
    /bin/sh
    echo "Shell exited. Type 'exit' again to power off."
    poweroff -f 2>/dev/null || reboot -f 2>/dev/null || halt -f 2>/dev/null
    sleep 2
done
EOF
    chmod +x init
    rm -rf linuxrc
    find . | cpio -o -H newc > $BOOTABLE_DIR/init.cpio
    if [ ! -f $BOOTABLE_DIR/init.cpio ]; then
        log_error "initramfs creation failed: init.cpio not found."
        exit 1
    fi
}

# creates a disk image
# formats it (FAT)
# installs Syslinux
# copies kernel + initramfs
# prepares it for boot (QEMU/real)
function make_bootable_img()
{
    log_info "Creating bootable FAT image..."
    cd $BOOTABLE_DIR
    dd if=/dev/zero of=boot bs=1M count=50
    mkfs -t fat boot
    syslinux boot
    mkdir -p mount-dir
    if command -v mcopy &>/dev/null; then
        log_info "Using mcopy to copy files into FAT image."
        mcopy -i boot bzImage ::bzImage
        mcopy -i boot init.cpio ::init.cpio
    else
        log_warn "mcopy not found, falling back to mount/umount. This may fail in CI."
        mount -o loop boot mount-dir
        cp $BOOTABLE_DIR/bzImage $BOOTABLE_DIR/init.cpio mount-dir
        umount mount-dir
    fi
    log_info "Bootable image created at $BOOTABLE_DIR/boot"
}

function build()
{
    log_info "Starting build process..."
    sync_src
    build_linux
    mkdir -p $BOOTABLE_DIR
    if [ ! -f $LINUX_SRC/arch/x86/boot/bzImage ]; then
        log_error "bzImage not found after kernel build. Aborting."
        exit 1
    fi
    cp $LINUX_SRC/arch/x86/boot/bzImage $BOOTABLE_DIR/
    build_busybox
    do_initramfs
    make_bootable_img
    log_info "Build process completed successfully."
}

function main()
{
    build
}

main "$@"