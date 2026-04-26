#!/usr/bin/env bash

# =========================================================
#   virtualization-checker.version.04.sh
# =========================================================

# =========================================================
# Linux Virtualization Environment Diagnostic Script
# FIXED: binary-aware + package-aware architecture
# =========================================================

set -u

GREEN="\e[32m"
RED="\e[31m"
YELLOW="\e[33m"
BLUE="\e[34m"
CYAN="\e[36m"
RESET="\e[0m"

CHANGED=0

# =========================================================
# UI HELPERS
# =========================================================
section() {
    echo -e "\n${BLUE}=================================================${RESET}"
    echo -e "${CYAN}$1${RESET}"
    echo -e "${BLUE}=================================================${RESET}"
}

ok() { echo -e "${GREEN}[OK]${RESET} $1"; }
warn() { echo -e "${YELLOW}[WARN]${RESET} $1"; }
fail() { echo -e "${RED}[FAIL]${RESET} $1"; }

exists() { command -v "$1" >/dev/null 2>&1; }

ask() {
    local prompt="$1"
    while true; do
        read -rp "$prompt [y/n]: " yn
        case "$yn" in
            [Yy]*) return 0 ;;
            [Nn]*) return 1 ;;
            *) echo "Please answer y or n." ;;
        esac
    done
}

# =========================================================
# PACKAGE VERSION CHECK (APT-BASED)
# =========================================================
check_package() {
    local pkg="$1"

    if dpkg -s "$pkg" >/dev/null 2>&1; then

        local installed candidate
        installed=$(dpkg-query -W -f='${Version}' "$pkg" 2>/dev/null)
        candidate=$(apt-cache policy "$pkg" | awk '/Candidate:/ {print $2}')

        ok "$pkg installed"
        echo "  Installed : $installed"
        echo "  Candidate : $candidate"

        if [[ "$installed" != "$candidate" ]]; then
            warn "$pkg is outdated"

            if ask "Upgrade $pkg?"; then
                sudo apt install --only-upgrade -y "$pkg"
                CHANGED=1
            fi
        else
            ok "$pkg up to date"
        fi

    else
        warn "$pkg not installed"

        if ask "Install $pkg?"; then
            sudo apt install -y "$pkg"
            CHANGED=1
        fi
    fi
}

# =========================================================
# BINARY → PACKAGE MAPPING (IMPORTANT FIX)
# =========================================================
declare -A BIN_TO_PKG=(
    [virt-host-validate]="libvirt-clients"
    [virsh]="libvirt-clients"
    [qemu-system-x86_64]="qemu-system-x86"
    [qemu-img]="qemu-utils"
    [VBoxManage]="virtualbox"
    [kvm-ok]="cpu-checker"
)

check_binary_package() {
    local bin="$1"
    local pkg="${BIN_TO_PKG[$bin]}"

    if exists "$bin"; then
        ok "$bin available"

        # optional version output
        case "$bin" in
            virsh) virsh version | head -n 1 ;;
            VBoxManage) VBoxManage --version ;;
            qemu-system-x86_64) qemu-system-x86_64 --version | head -n 1 ;;
        esac

    else
        warn "$bin missing"

        if [[ -n "${pkg:-}" ]]; then
            if ask "Install $pkg to provide $bin?"; then
                sudo apt install -y "$pkg"
                CHANGED=1
            fi
        else
            warn "No package mapping found for $bin"
        fi
    fi
}

# =========================================================
# STEP 1: PACKAGE AUDIT (UPDATES FIRST)
# =========================================================
section "PACKAGE VERSION AUDIT"

if ask "Run apt update first?"; then
    sudo apt update
fi

PACKAGES=(
    cpu-checker
    qemu-system-x86
    qemu-utils
    libvirt-daemon-system
    libvirt-clients
    virt-manager
    virt-install
    ovmf
    virtualbox
)

for pkg in "${PACKAGES[@]}"; do
    echo
    check_package "$pkg"
done

# =========================================================
# STEP 2: BINARY VALIDATION LAYER
# =========================================================
section "BINARY TOOL VALIDATION"

for bin in "${!BIN_TO_PKG[@]}"; do
    echo
    check_binary_package "$bin"
done

# =========================================================
# RE-RUN IF CHANGES WERE MADE
# =========================================================
if [[ "$CHANGED" -eq 1 ]]; then
    section "SYSTEM CHANGES DETECTED"

    if ask "Changes were made. Re-run full diagnostics?"; then
        exec "$0"
    fi
fi

# =========================================================
# DIAGNOSTICS START
# =========================================================
section "HOST INFORMATION"

hostnamectl 2>/dev/null || warn "hostnamectl unavailable"

echo
echo "Virtualization detection:"
if exists systemd-detect-virt; then
    systemd-detect-virt
fi

# =========================================================
section "CPU VIRTUALIZATION"
if grep -Eq '(vmx|svm)' /proc/cpuinfo; then
    ok "CPU virtualization supported"
else
    fail "No virtualization extensions detected"
fi

# =========================================================
section "KERNEL MODULES"

MODULES=(kvm kvm_amd kvm_intel vboxdrv vboxnetflt vboxnetadp)

for m in "${MODULES[@]}"; do
    lsmod | grep -q "^$m" && ok "Module loaded: $m"
done

# =========================================================
section "KVM CHECK"

exists kvm-ok && kvm-ok || warn "kvm-ok not available"

# =========================================================
section "SERVICES"

SERVICES=(libvirtd virtlogd virtlockd virtualbox)

for s in "${SERVICES[@]}"; do
    if systemctl list-unit-files | grep -q "^$s"; then
        systemctl is-active "$s" && ok "$s active" || warn "$s inactive"
    fi
done

# =========================================================
section "VIRTUALIZATION VERSIONS"

exists qemu-system-x86_64 && qemu-system-x86_64 --version || warn "QEMU missing"
exists virsh && virsh version || warn "libvirt missing"
exists VBoxManage && VBoxManage --version || warn "VirtualBox missing"

# =========================================================
section "NETWORK"

ip -brief addr
echo
ip route

# =========================================================
section "VM PROCESSES"

ps -ef | grep -Ei 'qemu|VBox|virtualbox' | grep -v grep || warn "No VM processes"

# =========================================================
section "DISK IMAGES"

find "$HOME" /var/lib/libvirt \
    -type f \( -iname "*.qcow2" -o -iname "*.vdi" -o -iname "*.vmdk" -o -iname "*.img" \) \
    2>/dev/null

# =========================================================
section "IOMMU STATUS"

if sudo -n true 2>/dev/null; then
    sudo dmesg | grep -Ei 'iommu|amd-vi|intel-iommu' || warn "No IOMMU detected"
else
    warn "Run with sudo for full IOMMU diagnostics"
fi

# =========================================================
section "FINAL SUMMARY"

ok "Diagnostics complete"
echo "System virtualization stack check finished"
