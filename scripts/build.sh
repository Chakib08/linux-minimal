#!/bin/bash
set -euo pipefail

source "${CI_PROJECT_DIR}/${SCRIPTS_NAME}/utils.sh"
# ----------------------------
# Dependencies
# ----------------------------
REQUIRED_CMDS="git make gcc cpio dd mkfs.fat syslinux mount umount sed find wget tar"
for cmd in $REQUIRED_CMDS; do
    command -v "$cmd" &>/dev/null || {
        log_error "$cmd is required but not installed."
        exit 1
    }
done

# ----------------------------
# Sources
# ----------------------------
sync_src() {
    log_info "Syncing sources..."

    [ -d "$LINUX_SRC" ] || git clone --depth 1 https://github.com/torvalds/linux.git "$LINUX_SRC"
    [ -d "$BUSYBOX_SRC" ] || git clone --depth 1 https://git.busybox.net/busybox "$BUSYBOX_SRC"
}

# ----------------------------
# Kernel
# ----------------------------
configure_kernel() {
    log_info "Configuring kernel..."
    cd "$LINUX_SRC"

    make defconfig

    sed -i 's/# CONFIG_INET is not set/CONFIG_INET=y/' .config || true
    sed -i 's/# CONFIG_PACKET is not set/CONFIG_PACKET=y/' .config || true

    # IMPORTANT for SSH PTY support
    sed -i 's/# CONFIG_DEVPTS_FS is not set/CONFIG_DEVPTS_FS=y/' .config || true
}

build_linux() {
    log_info "Building kernel..."
    cd "$LINUX_SRC"

    make -j"$(nproc)"

    [ -f arch/x86/boot/bzImage ] || {
        log_error "Kernel build failed"
        exit 1
    }
}

# ----------------------------
# BusyBox
# ----------------------------
build_busybox() {
    log_info "Building BusyBox..."
    cd "$BUSYBOX_SRC"

    make defconfig

    sed -i 's/# CONFIG_STATIC is not set/CONFIG_STATIC=y/' .config || true
    sed -i 's/# CONFIG_IFCONFIG is not set/CONFIG_IFCONFIG=y/' .config || true
    sed -i 's/# CONFIG_IP is not set/CONFIG_IP=y/' .config || true
    sed -i 's/# CONFIG_UDHCPC is not set/CONFIG_UDHCPC=y/' .config || true

    make -j"$(nproc)"
}

# ----------------------------
# Dropbear
# ----------------------------
build_dropbear() {
    log_info "Building Dropbear..."

    local VER="2024.84"
    local SRC="$REPO_ROOT/dropbear"
    local TAR="$REPO_ROOT/dropbear.tar.bz2"

    if [ ! -d "$SRC" ]; then
        wget -O "$TAR" https://matt.ucc.asn.au/dropbear/releases/dropbear-$VER.tar.bz2
        tar xjf "$TAR"
        mv "dropbear-$VER" "$SRC"
    fi

    cd "$SRC"
    ./configure --prefix=/ --disable-zlib --disable-syslog >/dev/null
    make PROGRAMS="dropbear dropbearkey" LDFLAGS="-static" -j"$(nproc)"
}

# ----------------------------
# Initramfs PREPARE
# ----------------------------
prepare_initramfs() {
    log_info "Preparing initramfs..."

    rm -rf "$INITRAMFS"
    mkdir -p "$INITRAMFS"

    cd "$BUSYBOX_SRC"
    make CONFIG_PREFIX="$INITRAMFS" install

    cd "$INITRAMFS"

    mkdir -p dev proc sys etc tmp var root dev/pts

    # device nodes
    mknod -m 622 dev/console c 5 1 2>/dev/null || true
    mknod -m 666 dev/null c 1 3 2>/dev/null || true

    # user database (CRITICAL)
    echo "root:x:0:0:root:/root:/bin/sh" > etc/passwd
    echo "root::0:0:99999:7:::" > etc/shadow

    chmod 644 etc/passwd
    chmod 600 etc/shadow
}

# ----------------------------
# Install Dropbear
# ----------------------------
install_dropbear() {
    log_info "Installing Dropbear..."

    cd "$INITRAMFS"

    mkdir -p bin etc/dropbear var/lib/dropbear

    cp "$REPO_ROOT/dropbear/dropbear" bin/
    cp "$REPO_ROOT/dropbear/dropbearkey" bin/

    chmod +x bin/dropbear bin/dropbearkey

    bin/dropbearkey -t rsa -f etc/dropbear/dropbear_rsa_host_key >/dev/null 2>&1 || true
}

# ----------------------------
# INIT (PTY FIX INCLUDED HERE)
# ----------------------------
create_init() {
    log_info "Creating init..."

    cat > "$INITRAMFS/init" << 'EOF'
#!/bin/sh

export PATH=/sbin:/bin:/usr/sbin:/usr/bin

mount -t proc proc /proc
mount -t sysfs sysfs /sys
mount -t devtmpfs devtmpfs /dev 2>/dev/null || true

# 🔥 CRITICAL FIX: PTY support for SSH
mkdir -p /dev/pts
mount -t devpts devpts /dev/pts 2>/dev/null || true

echo "[init] system booted"

mkdir -p /root

# network (QEMU default)
ifconfig lo 127.0.0.1 up
ifconfig eth0 10.0.2.15 up 2>/dev/null || true
route add default gw 10.0.2.2 2>/dev/null || true

# SSH server
if [ -x /bin/dropbear ]; then
    echo "[init] starting ssh"
    /bin/dropbear -R -F -p 22 -B &
fi

echo "[init] ready"

while true; do
    /bin/sh
done
EOF

    chmod +x "$INITRAMFS/init"
}

# ----------------------------
# PACK INITRAMFS
# ----------------------------
pack_initramfs() {
    log_info "Packing initramfs..."

    cd "$INITRAMFS"
    find . -print0 | cpio --null -ov --format=newc > "$BOOTABLE_DIR/init.cpio"

    [ -f "$BOOTABLE_DIR/init.cpio" ] || {
        log_error "initramfs creation failed"
        exit 1
    }
}

# ----------------------------
# Boot image
# ----------------------------
make_bootable_img() {
    log_info "Creating boot image..."

    cd "$BOOTABLE_DIR"

    dd if=/dev/zero of=boot.img bs=1M count=64
    mkfs.fat boot.img
    syslinux boot.img || true

    cat > syslinux.cfg <<EOF
DEFAULT linux
LABEL linux
    KERNEL bzImage
    INITRD init.cpio
    APPEND console=ttyS0 init=/init
EOF

    if command -v mcopy &>/dev/null; then
        mcopy -i boot.img bzImage ::bzImage
        mcopy -i boot.img init.cpio ::init.cpio
        mcopy -i boot.img syslinux.cfg ::syslinux.cfg
    else
        mkdir -p mnt
        mount -o loop boot.img mnt
        cp bzImage init.cpio syslinux.cfg mnt/
        umount mnt
    fi
}

# ----------------------------
# BUILD PIPELINE
# ----------------------------
build() {
    sync_src

    configure_kernel
    build_linux
    build_busybox
    build_dropbear

    mkdir -p "$BOOTABLE_DIR"
    cp "$LINUX_SRC/arch/x86/boot/bzImage" "$BOOTABLE_DIR/"

    prepare_initramfs
    install_dropbear
    create_init
    pack_initramfs

    make_bootable_img

    log_info "Build complete"

    log_info "Run:"
    log_info "qemu-system-x86_64 -m 512 -drive file=$BOOTABLE_DIR/boot.img,format=raw -nographic -serial stdio -net user,hostfwd=tcp::2222-:22 -net nic"
}

build