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
# Configure kernel with networking
# ----------------------------
configure_kernel() {
    log_info "Configuring Linux kernel with networking support..."
    cd "$LINUX_SRC"
    make defconfig
    # Enable networking support
    sed -i 's/# CONFIG_NETWORKING is not set/CONFIG_NETWORKING=y/' .config || true
    sed -i 's/# CONFIG_INET is not set/CONFIG_INET=y/' .config || true
    sed -i 's/# CONFIG_NET_CORE is not set/CONFIG_NET_CORE=y/' .config || true
    log_info "Kernel networking enabled"
}

# ----------------------------
# Build kernel
# ----------------------------
build_linux() {
    log_info "Building Linux kernel..."

    cd "$LINUX_SRC"
    make -j"$(nproc)"

    if [ ! -f arch/x86/boot/bzImage ]; then
        log_error "Kernel build failed"
        exit 1
    fi
}

# ----------------------------
# Build BusyBox with networking
# ----------------------------
build_busybox() {
    log_info "Building BusyBox with networking..."

    cd "$BUSYBOX_SRC"

    make defconfig

    # static binary for initramfs
    sed -i 's/# CONFIG_STATIC is not set/CONFIG_STATIC=y/' .config || true
    
    # Enable networking applets
    sed -i 's/# CONFIG_IFCONFIG is not set/CONFIG_IFCONFIG=y/' .config || true
    sed -i 's/# CONFIG_PING is not set/CONFIG_PING=y/' .config || true
    sed -i 's/# CONFIG_UDHCPC is not set/CONFIG_UDHCPC=y/' .config || true
    sed -i 's/# CONFIG_WGET is not set/CONFIG_WGET=y/' .config || true
    sed -i 's/# CONFIG_IP is not set/CONFIG_IP=y/' .config || true

    make -j"$(nproc)"

    if [ ! -x "$BUSYBOX_SRC/busybox" ]; then
        log_error "BusyBox build failed"
        exit 1
    fi
}

# ----------------------------
# Build Dropbear SSH Server
# ----------------------------
build_dropbear() {
    log_info "Building Dropbear SSH server..."
    
    local DROPBEAR_SRC="$REPO_ROOT/dropbear"
    local DROPBEAR_VERSION="2024.84"
    
    if [ ! -d "$DROPBEAR_SRC" ]; then
        log_info "Downloading Dropbear $DROPBEAR_VERSION..."
        cd "$REPO_ROOT"
        wget -q https://mirror.dropbear.io.nz/releases/dropbear-$DROPBEAR_VERSION.tar.bz2 || \
        wget -q https://github.com/mkj/dropbear/releases/download/v$DROPBEAR_VERSION/dropbear-$DROPBEAR_VERSION.tar.bz2
        tar xjf dropbear-$DROPBEAR_VERSION.tar.bz2
        mv dropbear-$DROPBEAR_VERSION dropbear
        rm dropbear-$DROPBEAR_VERSION.tar.bz2
    fi
    
    cd "$DROPBEAR_SRC"
    ./configure --prefix=/ --disable-zlib 2>&1 | grep -v "checking" || true
    make -j"$(nproc)" PROGRAMS="dropbear dropbearkey" 2>&1 | tail -5
    
    if [ ! -f dropbear ] || [ ! -f dropbearkey ]; then
        log_warn "Dropbear build failed, skipping SSH support"
        return 1
    fi
    log_info "Dropbear built successfully"
}

# ----------------------------
# Install Dropbear to initramfs
# ----------------------------
install_dropbear() {
    local DROPBEAR_SRC="$REPO_ROOT/dropbear"
    
    if [ ! -f "$DROPBEAR_SRC/dropbear" ]; then
        log_warn "Dropbear binary not found, skipping SSH installation"
        return 1
    fi
    
    log_info "Installing Dropbear to initramfs..."
    cd "$INITRAMFS"
    
    mkdir -p bin etc/dropbear var/lib/dropbear
    cp "$DROPBEAR_SRC/dropbear" bin/
    cp "$DROPBEAR_SRC/dropbearkey" bin/
    
    # Create SSH host keys
    if [ ! -f etc/dropbear/dropbear_rsa_host_key ]; then
        ./bin/dropbearkey -t rsa -f etc/dropbear/dropbear_rsa_host_key 2>/dev/null || true
    fi
    if [ ! -f etc/dropbear/dropbear_ecdsa_host_key ]; then
        ./bin/dropbearkey -t ecdsa -f etc/dropbear/dropbear_ecdsa_host_key 2>/dev/null || true
    fi
    
    log_info "Dropbear SSH server installed"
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
    # PID1 INIT with Networking & SSH
    # ----------------------------
    cat > init << 'EOF'
#!/bin/sh

export PATH=/sbin:/bin:/usr/sbin:/usr/bin

# Signal handlers for graceful shutdown
trap 'reboot -f' SIGTERM
trap 'poweroff -f' SIGINT

# Mount essential filesystems
mount -t proc proc /proc
mount -t sysfs sysfs /sys
mount -t devtmpfs devtmpfs /dev 2>/dev/null || true
mount -t tmpfs tmpfs /tmp
mount -t tmpfs tmpfs /var

# Create necessary directories
mkdir -p /var/lib /var/log /var/run

echo "[init] System initialized"
echo "[init] Configuring network interface..."

# Configure loopback interface
ifconfig lo 127.0.0.1 up

# Try to configure eth0 with DHCP
if [ -d /sys/class/net/eth0 ]; then
    ifconfig eth0 up
    echo "[init] Attempting DHCP on eth0..."
    udhcpc -i eth0 2>/dev/null || ifconfig eth0 192.168.1.100
fi

# Start Dropbear SSH if available
if [ -f /bin/dropbear ]; then
    echo "[init] Starting Dropbear SSH server..."
    mkdir -p /var/lib/dropbear
    /bin/dropbear -R -F -p 22 2>/dev/null &
    SSH_PID=$!
    echo "[init] Dropbear running (PID: $SSH_PID)"
    echo "[init] SSH: try 'ssh -o StrictHostKeyChecking=no -l root <ip>'"
fi

echo "[init] System ready. Welcome!"
echo ""

while true; do
    /bin/sh
    echo "[init] shell exited, type 'exit' to power off"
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
    configure_kernel
    build_linux
    build_busybox
    build_dropbear || log_warn "Dropbear build skipped"
    mkdir -p "$BOOTABLE_DIR"
    cp "$LINUX_SRC/arch/x86/boot/bzImage" "$BOOTABLE_DIR/"

    do_initramfs
    install_dropbear || log_warn "Dropbear installation skipped"
    make_bootable_img

    log_info "Build completed successfully."
    log_info "Image ready at: $BOOTABLE_DIR/boot.img"
    log_info "To boot with QEMU:"
    log_info "  qemu-system-x86_64 -m 512M -drive format=raw,file=$BOOTABLE_DIR/boot.img -boot c -serial stdio -nographic"
}

main() {
    build
}

main "$@"