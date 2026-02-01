#!/bin/bash
# Expunge ISO QEMU Test Harness
# Usage: ./test-iso.sh /path/to/expunge.iso [timeout_seconds]

set -e

ISO_PATH="${1:?Usage: $0 <iso-path> [timeout]}"
TIMEOUT="${2:-120}"
TIMESTAMP=$(date +%Y%m%d-%H%M%S)
LOG_FILE="$HOME/expunge-testing/logs/boot-${TIMESTAMP}.log"
TEST_DRIVES="$HOME/expunge-testing/drives"

mkdir -p "$HOME/expunge-testing/logs"
mkdir -p "$TEST_DRIVES"

echo "=== Setting up virtual test drives ==="
[[ -f "$TEST_DRIVES/sata1.qcow2" ]] || qemu-img create -f qcow2 "$TEST_DRIVES/sata1.qcow2" 50G
[[ -f "$TEST_DRIVES/sata2.qcow2" ]] || qemu-img create -f qcow2 "$TEST_DRIVES/sata2.qcow2" 100G
[[ -f "$TEST_DRIVES/nvme1.qcow2" ]] || qemu-img create -f qcow2 "$TEST_DRIVES/nvme1.qcow2" 250G

echo ""
echo "=== Expunge ISO Test ==="
echo "ISO:     $ISO_PATH"
echo "Timeout: ${TIMEOUT}s"
echo "Log:     $LOG_FILE"
echo ""
echo "Starting QEMU... (Ctrl+A, X to exit early)"
echo "==========================================="
echo ""

timeout "$TIMEOUT" qemu-system-x86_64 \
    -enable-kvm \
    -m 4096 \
    -smp 2 \
    -cdrom "$ISO_PATH" \
    -boot d \
    -nographic \
    -serial mon:stdio \
    -drive file="$TEST_DRIVES/sata1.qcow2",format=qcow2,if=virtio,id=sata1 \
    -drive file="$TEST_DRIVES/sata2.qcow2",format=qcow2,if=ide,id=sata2 \
    -drive file="$TEST_DRIVES/nvme1.qcow2",format=qcow2,if=none,id=nvme0 \
    -device nvme,drive=nvme0,serial=FAKESERIAL001 \
    -netdev user,id=net0 \
    -device virtio-net-pci,netdev=net0 \
    -no-reboot \
    2>&1 | tee "$LOG_FILE" || true

echo ""
echo "==========================================="
echo "=== Test Complete ==="
echo "Log saved: $LOG_FILE"
echo ""

echo "=== Quick Analysis ==="
if grep -qi "kernel panic" "$LOG_FILE"; then
    echo "KERNEL PANIC DETECTED"
    grep -i "kernel panic" "$LOG_FILE" | head -3
elif grep -qi "expunge" "$LOG_FILE" && grep -qi "detected\|drive\|disk" "$LOG_FILE"; then
    echo "Boot appears successful - Expunge started"
    grep -iE "sd[a-z]|nvme|drive|disk|detect" "$LOG_FILE" | tail -20
else
    echo "Boot status unclear - review log"
    echo ""
    echo "Last 30 lines:"
    tail -30 "$LOG_FILE"
fi
