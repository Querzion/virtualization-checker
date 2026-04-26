#!/usr/bin/env bash

# =========================================================
#   virtualization-checker.version.05.sh
# =========================================================


set -u

# =========================================================
# COLORS
# =========================================================
GREEN="\e[32m"
RED="\e[31m"
YELLOW="\e[33m"
BLUE="\e[34m"
CYAN="\e[36m"
MAGENTA="\e[35m"
RESET="\e[0m"

CHANGED=0

# =========================================================
# HELPERS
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
# PACKAGE CHECK (VERSION AWARE)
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
        warn "$pkg NOT installed"

        if ask "Install $pkg?"; then
            sudo apt install -y "$pkg"
            CHANGED=1
        fi
    fi
}

# =========================================================
# BINARY → PACKAGE MAP
# =========================================================
declare -A BIN_TO_PKG=(
    [virsh]="libvirt-clients"
    [virt-host-validate]="libvirt-clients"
    [qemu-system-x86_64]="qemu-system-x86"
    [qemu-img]="qemu-utils"
    [VBoxManage]="virtualbox"
    [kvm-ok]="cpu-checker"
)

check_binary() {
    local bin="$1"
    local pkg="${BIN_TO_PKG[$bin]:-}"

    if exists "$bin"; then
        ok "$bin available"

        case "$bin" in
            virsh) virsh version | head -n 1 ;;
            VBoxManage) VBoxManage --version ;;
            qemu-system-x86_64) qemu-system-x86_64 --version | head -n 1 ;;
        esac
    else
        warn "$bin missing"

        if [[ -n "$pkg" ]]; then
            if ask "Install $pkg (provides $bin)?"; then
                sudo apt install -y "$pkg"
                CHANGED=1
            fi
        fi
    fi
}

# =========================================================
# STEP 1: CURRENT SYSTEM STATE (NO MODIFICATION)
# =========================================================
section "SYSTEM STATE SNAPSHOT"

echo "Virtualization detection:"
exists systemd-detect-virt && systemd-detect-virt || warn "systemd-detect-virt missing"

echo
echo "CPU flags:"
grep -Eq '(vmx|svm)' /proc/cpuinfo && ok "Virtualization supported" || fail "No VT-x/AMD-V"

echo
echo "Kernel modules:"
for m in kvm kvm_amd kvm_intel; do
    lsmod | grep -q "^$m" && ok "$m loaded"
done

# =========================================================
# STEP 2: VERSION + INSTALL CHECKS
# =========================================================
section "VERSION & PACKAGE AUDIT"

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

for p in "${PACKAGES[@]}"; do
    echo
    check_package "$p"
done

# binary validation
section "BINARY VALIDATION"
for b in "${!BIN_TO_PKG[@]}"; do
    echo
    check_binary "$b"
done

# =========================================================
# RE-RUN LOGIC (IMPORTANT FIX)
# =========================================================
if [[ "$CHANGED" -eq 1 ]]; then
    section "CHANGES DETECTED"

    if ask "System was modified. Re-run full diagnostic?"; then
        exec "$0"
    fi
fi

# =========================================================
# STEP 3: FULL DIAGNOSTICS
# =========================================================
section "KVM CHECK"

exists kvm-ok && kvm-ok || warn "kvm-ok not installed"

section "SERVICES"

for s in libvirtd virtlogd virtlockd; do
    systemctl is-active "$s" >/dev/null 2>&1 && ok "$s active" || warn "$s inactive"
done

section "VERSIONS"

exists qemu-system-x86_64 && qemu-system-x86_64 --version || warn "QEMU missing"
exists virsh && virsh version || warn "libvirt missing"
exists VBoxManage && VBoxManage --version || warn "VirtualBox missing"

section "NETWORK"

ip -brief addr
echo
ip route

section "VM PROCESSES"

ps -ef | grep -Ei 'qemu|VBox' | grep -v grep || warn "No VM processes"

section "DISK IMAGES"

find "$HOME" /var/lib/libvirt \
    -type f \( -iname "*.qcow2" -o -iname "*.vdi" -o -iname "*.vmdk" \) \
    2>/dev/null

section "IOMMU"

sudo dmesg | grep -Ei 'iommu|amd-vi|intel-iommu' || warn "No IOMMU logs"

section "FINAL"

ok "Virtualization stack audit complete"
