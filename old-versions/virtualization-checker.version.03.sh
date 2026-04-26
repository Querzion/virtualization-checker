#!/usr/bin/env bash

# =========================================================
#   virtualization-checker.version.03.sh
# =========================================================

set -u

# =========================================================
# Colors
# =========================================================
GREEN="\e[32m"
RED="\e[31m"
YELLOW="\e[33m"
BLUE="\e[34m"
CYAN="\e[36m"
MAGENTA="\e[35m"
RESET="\e[0m"

# =========================================================
# UI helpers
# =========================================================
section() {
    echo -e "\n${BLUE}=================================================${RESET}"
    echo -e "${CYAN}$1${RESET}"
    echo -e "${BLUE}=================================================${RESET}"
}

ok() { echo -e "${GREEN}[OK]${RESET} $1"; }
warn() { echo -e "${YELLOW}[WARN]${RESET} $1"; }
fail() { echo -e "${RED}[FAIL]${RESET} $1"; }
info() { echo -e "${MAGENTA}[INFO]${RESET} $1"; }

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
# STATE
# =========================================================
CHANGED=0

# =========================================================
# PACKAGE HANDLER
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
            ok "$pkg is up to date"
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
# STEP 1: UPDATE PACKAGES FIRST
# =========================================================
section "PACKAGE & VERSION AUDIT (PRIORITY STEP)"

if ask "Run apt update first?"; then
    sudo apt update
fi

PACKAGES=(
    cpu-checker
    qemu-system-x86
    qemu-utils
    libvirt-daemon
    libvirt-clients
    virt-manager
    virt-install
    virt-host-validate
    ovmf
    virtualbox
)

for pkg in "${PACKAGES[@]}"; do
    echo
    check_package "$pkg"
done

# =========================================================
# RE-RUN DECISION
# =========================================================
if [[ "$CHANGED" -eq 1 ]]; then
    section "SYSTEM UPDATED"

    if ask "Packages were changed. Re-run full diagnostics now?"; then
        echo -e "${CYAN}Restarting script...${RESET}"
        exec "$0"
    fi
fi

# =========================================================
# STEP 2: FULL DIAGNOSTICS (RUN AFTER STABILITY)
# =========================================================

section "HOST INFORMATION"
hostnamectl 2>/dev/null || warn "hostnamectl unavailable"

echo
echo "Virtualization detection:"
if exists systemd-detect-virt; then
    systemd-detect-virt
else
    warn "systemd-detect-virt missing"
fi

# =========================================================
section "CPU VIRTUALIZATION"
if grep -Eq '(vmx|svm)' /proc/cpuinfo; then
    ok "Virtualization extensions present"
else
    fail "No CPU virtualization support detected"
fi

# =========================================================
section "KERNEL MODULES"
MODULES=(kvm kvm_amd kvm_intel vboxdrv vboxnetflt vboxnetadp)

for m in "${MODULES[@]}"; do
    if lsmod | grep -q "^$m"; then
        ok "Module loaded: $m"
    fi
done

# =========================================================
section "KVM CHECK"
if exists kvm-ok; then
    kvm-ok
else
    warn "kvm-ok not installed"
fi

# =========================================================
section "SERVICES"
SERVICES=(libvirtd virtlogd virtlockd virtualbox)

for s in "${SERVICES[@]}"; do
    if systemctl list-unit-files | grep -q "^$s"; then
        state=$(systemctl is-active "$s" 2>/dev/null)
        echo "$s -> $state"
    fi
done

# =========================================================
section "QEMU / LIBVIRT / VIRTUALBOX VERSIONS"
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
section "IOMMU"
if sudo -n true 2>/dev/null; then
    sudo dmesg | grep -Ei 'iommu|amd-vi|intel-iommu' || warn "No IOMMU logs"
else
    warn "Run with sudo for full IOMMU visibility"
fi

# =========================================================
section "FINAL SUMMARY"
ok "Diagnostics complete"
echo "System is ready for virtualization checks"
