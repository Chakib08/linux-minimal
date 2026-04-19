#!/bin/bash

# SSH Testing Script for Minimal Linux Distro
# Tests SSH connectivity and basic commands

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/utils.sh"

SSH_PORT=2222
SSH_HOST="127.0.0.1"
SSH_KEY_OPTS="-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=5"

log_info "SSH Testing Script"
log_info "=================="
log_info ""
log_info "SSH Configuration:"
log_info "  Host: $SSH_HOST"
log_info "  Port: $SSH_PORT"
log_info "  User: root"
log_info ""

# Wait for SSH to be ready
log_info "Waiting for SSH server to be ready..."
max_attempts=30
attempt=0

while [ $attempt -lt $max_attempts ]; do
    if timeout 2 ssh $SSH_KEY_OPTS -p $SSH_PORT root@$SSH_HOST "echo 'SSH is ready'" 2>/dev/null; then
        log_info "✓ SSH server is ready!"
        break
    fi
    attempt=$((attempt + 1))
    echo -n "."
    sleep 1
done

echo ""

if [ $attempt -eq $max_attempts ]; then
    log_error "SSH server not responding after ${max_attempts} seconds"
    log_error "Make sure QEMU is running and Dropbear SSH server is started"
    exit 1
fi

log_info ""
log_info "Running SSH Tests"
log_info "=================="
log_info ""

# Test 1: Simple echo
log_info "Test 1: Echo command"
ssh $SSH_KEY_OPTS -p $SSH_PORT root@$SSH_HOST "echo 'Hello from Minimal Linux!'"
log_info "✓ Test 1 passed"
log_info ""

# Test 2: System information
log_info "Test 2: System information"
ssh $SSH_KEY_OPTS -p $SSH_PORT root@$SSH_HOST "uname -a"
log_info "✓ Test 2 passed"
log_info ""

# Test 3: Network configuration
log_info "Test 3: Network interfaces"
ssh $SSH_KEY_OPTS -p $SSH_PORT root@$SSH_HOST "ifconfig"
log_info "✓ Test 3 passed"
log_info ""

# Test 4: Process list
log_info "Test 4: Running processes"
ssh $SSH_KEY_OPTS -p $SSH_PORT root@$SSH_HOST "ps aux"
log_info "✓ Test 4 passed"
log_info ""

# Test 5: Disk usage
log_info "Test 5: Disk usage"
ssh $SSH_KEY_OPTS -p $SSH_PORT root@$SSH_HOST "df -h"
log_info "✓ Test 5 passed"
log_info ""

# Test 6: Network connectivity (ping)
log_info "Test 6: Network connectivity (ping google.com)"
ssh $SSH_KEY_OPTS -p $SSH_PORT root@$SSH_HOST "ping -c 2 8.8.8.8" || log_warn "Ping may not work in all network configurations"
log_info "✓ Test 6 completed"
log_info ""

log_info "All SSH tests completed successfully!"
log_info ""
log_info "You can now connect to the system with:"
echo "  ssh -p $SSH_PORT root@$SSH_HOST"
