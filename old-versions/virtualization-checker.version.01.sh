#!/usr/bin/env bash

# =========================================================
#   virtualization-checker.version.01.sh
# =========================================================

# =========================================================
# Linux Virtualization Environment Diagnostic Script
# Supports:
# - KVM
# - QEMU
# - Libvirt
# - VirtualBox
# - IOMMU
# - Networking
# - VM discovery
# - QCOW2 / VDI discovery
# =========================================================

set -u

GREEN="\e[32m"
RED="\e[31m"
YELLOW="\e[33m"
BLUE="\e[34m"
CYAN="\e[36m"
RESET="\e[0m"

section() {
    echo -e "\n${BLUE}=================================================${RESET}"
    echo -e "${CYAN}$1${RESET}"
    echo -e "${BLUE}=================================================${RESET}"
}

ok() {
    echo -e "${GREEN}[OK]${RESET} $1"
}

warn() {
    echo -e "${YELLOW}[WARN]${RESET} $1"
}

fail() {
    echo -e "${RED}[FAIL]${RESET} $1"
}

exists() {
    command -v "$1" >/dev/null 2>&1
}

# =========================================================
section "HOST INFORMATION"

hostnamectl 2>/dev/null || warn "hostnamectl unavailable"

echo
echo "Virtualization detection:"
if exists systemd-detect-virt; then
    systemd-detect-virt
else
    warn "systemd-detect-virt not installed"
fi

# =========================================================
section "CPU VIRTUALIZATION"

if grep -Eq '(vmx|svm)' /proc/cpuinfo; then
    ok "CPU virtualization extensions detected"

    echo
    lscpu | grep -i virtualization || true
else
    fail "No virtualization extensions found"
fi

# =========================================================
section "KERNEL MODULES"

MODULES=(
    kvm
    kvm_amd
    kvm_intel
    vboxdrv
    vboxnetflt
    vboxnetadp
)

for mod in "${MODULES[@]}"; do
    if lsmod | grep -q "^${mod}"; then
        ok "Loaded module: $mod"
    fi
done

# =========================================================
section "INSTALLED SOFTWARE"

PACKAGES=(
    qemu-system-x86
    qemu-utils
    libvirt-daemon
    libvirt-clients
    virt-manager
    virt-install
    ovmf
    virtualbox
)

for pkg in "${PACKAGES[@]}"; do
    if dpkg -s "$pkg" >/dev/null 2>&1; then
        VERSION=$(dpkg -s "$pkg" | awk -F': ' '/Version/ {print $2}')
        ok "$pkg installed ($VERSION)"
    else
        warn "$pkg not installed"
    fi
done

# =========================================================
section "KVM STATUS"

if exists kvm-ok; then
    kvm-ok
else
    warn "cpu-checker/kvm-ok not installed"
fi

# =========================================================
section "SYSTEMD SERVICES"

SERVICES=(
    libvirtd
    virtlogd
    virtlockd
    virtualbox
)

for svc in "${SERVICES[@]}"; do
    if systemctl list-unit-files | grep -q "^${svc}"; then
        STATUS=$(systemctl is-active "$svc" 2>/dev/null)

        if [[ "$STATUS" == "active" ]]; then
            ok "$svc is active"
        else
            warn "$svc is installed but inactive ($STATUS)"
        fi
    fi
done

# =========================================================
section "LIBVIRT CONNECTIONS"

if exists virsh; then

    echo
    echo "=== qemu:///system ==="
    virsh -c qemu:///system list --all 2>/dev/null || warn "Cannot access qemu:///system"

    echo
    echo "=== qemu:///session ==="
    virsh -c qemu:///session list --all 2>/dev/null || warn "Cannot access qemu:///session"

else
    warn "virsh not installed"
fi

# =========================================================
section "RUNNING VM PROCESSES"

VM_PROCESSES=$(ps -ef | grep -Ei 'qemu-system|virtualboxvm|VBoxHeadless' | grep -v grep || true)

if [[ -n "$VM_PROCESSES" ]]; then
    ok "Running virtualization processes found"
    echo
    echo "$VM_PROCESSES"
else
    warn "No active VM processes found"
fi

# =========================================================
section "VIRTUALBOX VMS"

if exists VBoxManage; then

    echo
    VBoxManage list vms || true

    echo
    echo "Running VMs:"
    VBoxManage list runningvms || true

else
    warn "VBoxManage unavailable"
fi

# =========================================================
section "NETWORKING"

echo
echo "Interfaces:"
ip -brief addr

echo
echo "Bridges:"
bridge link 2>/dev/null || warn "bridge utility unavailable"

echo
echo "Routes:"
ip route

# =========================================================
section "LIBVIRT NETWORKS"

if exists virsh; then
    virsh net-list --all 2>/dev/null || true
fi

# =========================================================
section "STORAGE POOLS"

if exists virsh; then
    virsh pool-list --all 2>/dev/null || true
fi

# =========================================================
section "VM DISK IMAGES"

echo "Searching for VM disk images..."

find /var/lib/libvirt \
     "$HOME" \
     -type f \
     \( \
        -iname "*.qcow2" -o \
        -iname "*.img"   -o \
        -iname "*.vdi"   -o \
        -iname "*.vmdk" \
     \) 2>/dev/null

# =========================================================
section "IOMMU STATUS"

if sudo -n true 2>/dev/null; then
    sudo dmesg | grep -Ei 'iommu|amd-vi|intel-iommu' || warn "No IOMMU messages found"
else
    warn "Run with sudo for full IOMMU diagnostics"
fi

echo
echo "IOMMU groups:"

if [[ -d /sys/kernel/iommu_groups ]]; then
    find /sys/kernel/iommu_groups/ -type l
else
    warn "IOMMU groups unavailable"
fi

# =========================================================
section "QEMU VERSION"

if exists qemu-system-x86_64; then
    qemu-system-x86_64 --version
else
    warn "QEMU not installed"
fi

# =========================================================
section "LIBVIRT VERSION"

if exists virsh; then
    virsh version
fi

# =========================================================
section "VIRTUALBOX VERSION"

if exists VBoxManage; then
    VBoxManage --version
fi

# =========================================================
section "HOST VALIDATION"

if exists virt-host-validate; then
    virt-host-validate
else
    warn "virt-host-validate not installed"
fi

# =========================================================
section "SUMMARY"

echo -e "${GREEN}Diagnostics complete.${RESET}"

echo
echo "Recommended next checks:"
echo "- GPU passthrough viability"
echo "- Hugepages"
echo "- CPU pinning"
echo "- NUMA topology"
echo "- Nested virtualization"
echo "- SPICE/VirtIO optimization"
echo "- VM autostart configuration"

echo
echo "Done."
