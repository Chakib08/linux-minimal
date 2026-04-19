#!/bin/bash
set -e

source ${CI_PROJECT_DIR}/${SCRIPTS_NAME}/utils.sh

function sync_src()
{
    # Get linux kernel src code
    if [ ! -d "$LINUX_SRC" ]; then
        git clone --depth 1 https://github.com/torvalds/linux.git "$LINUX_SRC"
    else
        echo "Linux source already exists at $LINUX_SRC, skipping clone."
    fi
    if [ ! -d "$BUSYBOX_SRC" ]; then
        git clone --depth 1 https://git.busybox.net/busybox "$BUSYBOX_SRC"
    else
        echo "BusyBox source already exists at $BUSYBOX_SRC, skipping clone."
    fi
}

function build_linux()
{
    cd $LINUX_SRC
    # Configure linux kernel (Generate .config)
    make defconfig # make menuconfig for interactive menu
    # Compile linux kernel
    make -j$(nproc)
}

function build_busybox()
{
    cd $BUSYBOX_SRC
    # Configure busybox
    make defconfig # make menuconfig for interactive menu
    sed -i 's/# CONFIG_STATIC is not set/CONFIG_STATIC=y/' .config
    # Compile busybox
    make -j$(nproc)
}

function do_initramfs()
{
    cd $BOOTABLE_DIR
    mkdir -p $INITRAMFS
    cd $BUSYBOX_SRC
    make CONFIG_PREFIX=$INITRAMFS install
    cd $INITRAMFS
    echo '#!/bin/sh' >> init
    echo "/bin/sh" >> init
    rm -rf linuxrc;
    chmod +x init
    find . | cpio -o -H newc > $BOOTABLE_DIR/init.cpio
}

# creates a disk image
# formats it (FAT)
# installs Syslinux
# copies kernel + initramfs
# prepares it for boot (QEMU/real)
function make_bootable_img()
{
    cd $BOOTABLE_DIR
    dd if=/dev/zero of=boot bs=1M count=50
    mkfs -t fat boot
    syslinux boot
    mkdir -p mount-dir
    mount -o loop boot mount-dir
    cp $BOOTABLE_DIR/bzImage $BOOTABLE_DIR/init.cpio mount-dir
    umount mount-dir
}

function build()
{
    # Clone linux kernel and busybox repos
    sync_src
    # Build linux kernel
    build_linux
    # Create boot dir and copy bzImage
    mkdir -p $BOOTABLE_DIR
    cp $LINUX_SRC/arch/x86/boot/bzImage $BOOTABLE_DIR/
    # Build busybox
    build_busybox
    # Create initramfs
    do_initramfs
    # Make bootable syslinux image
    make_bootable_img
}

function main()
{
    build
}

main "$@"