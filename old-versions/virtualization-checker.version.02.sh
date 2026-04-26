#!/usr/bin/env bash

# =========================================================
#   virtualization-checker.version.02.sh
# =========================================================

# =========================================================
# Advanced Linux Virtualization Environment Diagnostic Script
# Features:
# - Detect virtualization stack
# - Check installed versions
# - Compare against repository candidate versions
# - Offer install/update actions
# - KVM/QEMU/Libvirt/VirtualBox diagnostics
# - IOMMU checks
# - VM/network/storage discovery
# =========================================================

set -u

GREEN="\e[32m"
RED="\e[31m"
YELLOW="\e[33m"
BLUE="\e[34m"
CYAN="\e[36m"
MAGENTA="\e[35m"
RESET="\e[0m"

# =========================================================
# UI HELPERS
# =========================================================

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

info() {
    echo -e "${MAGENTA}[INFO]${RESET} $1"
}

exists() {
    command -v "$1" >/dev/null 2>&1
}

ask_yes_no() {
    local PROMPT="$1"

    while true; do
        read -rp "$PROMPT [y/n]: " yn

        case $yn in
            [Yy]* ) return 0 ;;
            [Nn]* ) return 1 ;;
            * ) echo "Please answer y or n." ;;
        esac
    done
}

# =========================================================
# PACKAGE MANAGEMENT
# =========================================================

install_package() {
    local PKG="$1"

    if ask_yes_no "Install $PKG?"; then
        sudo apt install -y "$PKG"
    fi
}

upgrade_package() {
    local PKG="$1"

    if ask_yes_no "Upgrade $PKG to latest repository version?"; then
        sudo apt install --only-upgrade -y "$PKG"
    fi
}

check_package() {

    local PKG="$1"

    if dpkg -s "$PKG" >/dev/null 2>&1; then

        INSTALLED_VERSION=$(dpkg-query -W -f='${Version}' "$PKG" 2>/dev/null)
        CANDIDATE_VERSION=$(apt-cache policy "$PKG" | awk '/Candidate:/ {print $2}')

        ok "$PKG installed"

        echo "Installed : $INSTALLED_VERSION"
        echo "Candidate : $CANDIDATE_VERSION"

        if [[ "$INSTALLED_VERSION" != "$CANDIDATE_VERSION" ]]; then
            warn "$PKG is outdated"
            upgrade_package "$PKG"
        else
            ok "$PKG is up to date"
        fi

    else
        warn "$PKG is not installed"
        install_package "$PKG"
    fi
}

# =========================================================
# START
# =========================================================

section "APT UPDATE"

if ask_yes_no "Refresh package lists first?"; then
    sudo apt update
fi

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

FOUND_MODULE=0

for mod in "${MODULES[@]}"; do
    if lsmod | grep -q "^${mod}"; then
        ok "Loaded module: $mod"
        FOUND_MODULE=1
    fi
done

if [[ "$FOUND_MODULE" -eq 0 ]]; then
    warn "No virtualization kernel modules currently loaded"
fi

# =========================================================
section "PACKAGE VERSION CHECKS"

PACKAGES=(
    cpu-checker
    qemu-system-x86
    qemu-utils
    libvirt-daemon
    libvirt-clients
    virt-manager
    virt-install
    ovmf
    virt-host-validate
    virtualbox
)

for pkg in "${PACKAGES[@]}"; do
    echo
    check_package "$pkg"
done

# =========================================================
section "KVM STATUS"

if exists kvm-ok; then
    kvm-ok
else
    warn "kvm-ok unavailable"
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
            warn "$svc inactive ($STATUS)"

            if ask_yes_no "Start $svc?"; then
                sudo systemctl start "$svc"
            fi

            if ask_yes_no "Enable $svc at boot?"; then
                sudo systemctl enable "$svc"
            fi
        fi

    else
        warn "$svc service not found"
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
    warn "virsh unavailable"
fi

# =========================================================
section "RUNNING VM PROCESSES"

VM_PROCESSES=$(ps -ef | grep -Ei 'qemu-system|virtualboxvm|VBoxHeadless' | grep -v grep || true)

if [[ -n "$VM_PROCESSES" ]]; then
    ok "Running VM processes detected"

    echo
    echo "$VM_PROCESSES"

else
    warn "No active VM processes detected"
fi

# =========================================================
section "VIRTUALBOX VMS"

if exists VBoxManage; then

    echo
    echo "Registered VMs:"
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
echo "Bridge interfaces:"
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
section "VM DISK DISCOVERY"

echo "Searching for VM disks..."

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

    sudo dmesg | grep -Ei 'iommu|amd-vi|intel-iommu' \
        || warn "No IOMMU messages found"

else
    warn "Run script with sudo for full IOMMU diagnostics"
fi

echo
echo "IOMMU Groups:"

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
else
    warn "virsh unavailable"
fi

# =========================================================
section "VIRTUALBOX VERSION"

if exists VBoxManage; then
    VBoxManage --version
else
    warn "VirtualBox unavailable"
fi

# =========================================================
section "HOST VALIDATION"

if exists virt-host-validate; then
    virt-host-validate
else
    warn "virt-host-validate unavailable"
fi

# =========================================================
section "SUMMARY"

echo -e "${GREEN}Diagnostics complete.${RESET}"

echo
echo "Recommended advanced checks:"
echo "- GPU passthrough"
echo "- HugePages"
echo "- CPU pinning"
echo "- NUMA topology"
echo "- Nested virtualization"
echo "- VirtIO optimization"
echo "- SR-IOV"
echo "- SPICE acceleration"
echo "- VFIO binding"

echo
echo "Done."
