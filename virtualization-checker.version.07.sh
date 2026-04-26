#!/usr/bin/env bash

# =========================================================
#   virtualization-checker.version.07.sh
# =========================================================
# Linux Virtualization Environment Diagnostic Script
# - Distro-agnostic (Debian/Ubuntu, Fedora/RHEL, Arch, openSUSE)
# - Full diagnostic output (never stripped down)
# - Package version checks with upgrade prompts
# - Install missing packages with prompts
# - Post-install: enable services, set user permissions/groups
# - Runs package index refresh automatically (no prompt)
# - Prompts before any install or upgrade
# - Full systemctl status output per service (with journal lines)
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
CURRENT_USER="${SUDO_USER:-$USER}"

# =========================================================
# UI HELPERS
# =========================================================
section() {
    echo -e "\n${BLUE}=================================================${RESET}"
    echo -e "${CYAN}  $1${RESET}"
    echo -e "${BLUE}=================================================${RESET}"
}

ok()   { echo -e "${GREEN}[OK]${RESET}   $1"; }
warn() { echo -e "${YELLOW}[WARN]${RESET} $1"; }
fail() { echo -e "${RED}[FAIL]${RESET} $1"; }
info() { echo -e "${MAGENTA}[INFO]${RESET} $1"; }

exists() { command -v "$1" >/dev/null 2>&1; }

ask() {
    local prompt="$1"
    while true; do
        read -rp "$(echo -e "${CYAN}${prompt}${RESET} [y/n]: ")" yn
        case "$yn" in
            [Yy]*) return 0 ;;
            [Nn]*) return 1 ;;
            *) echo "Please answer y or n." ;;
        esac
    done
}

# =========================================================
# DETECT PACKAGE MANAGER & DISTRO FAMILY
# =========================================================
detect_pkg_manager() {
    if exists apt-get;    then PKG_MGR="apt";    DISTRO_FAMILY="debian"; return; fi
    if exists dnf;        then PKG_MGR="dnf";    DISTRO_FAMILY="fedora"; return; fi
    if exists yum;        then PKG_MGR="yum";    DISTRO_FAMILY="fedora"; return; fi
    if exists pacman;     then PKG_MGR="pacman"; DISTRO_FAMILY="arch";   return; fi
    if exists zypper;     then PKG_MGR="zypper"; DISTRO_FAMILY="suse";   return; fi
    PKG_MGR="unknown"
    DISTRO_FAMILY="unknown"
}

# =========================================================
# REFRESH PACKAGE INDEX (no prompt - user already consented by running script)
# =========================================================
refresh_package_index() {
    info "Refreshing package index..."
    case "$PKG_MGR" in
        apt)    sudo apt-get update -qq ;;
        dnf)    sudo dnf check-update -q --refresh 2>/dev/null; true ;;
        yum)    sudo yum check-update -q 2>/dev/null; true ;;
        pacman) sudo pacman -Sy --noconfirm 2>/dev/null ;;
        zypper) sudo zypper refresh -q ;;
        *)      warn "Cannot refresh index: unknown package manager" ;;
    esac
}

# =========================================================
# INSTALL A PACKAGE (with prompt)
# =========================================================
install_pkg() {
    local pkg="$1"
    if ask "  Install '$pkg'?"; then
        case "$PKG_MGR" in
            apt)    sudo apt-get install -y "$pkg" ;;
            dnf)    sudo dnf install -y "$pkg" ;;
            yum)    sudo yum install -y "$pkg" ;;
            pacman) sudo pacman -S --noconfirm "$pkg" ;;
            zypper) sudo zypper install -y "$pkg" ;;
            *)      warn "Unknown package manager, cannot install '$pkg'" ;;
        esac
        CHANGED=1
    fi
}

# =========================================================
# UPGRADE A PACKAGE (with prompt)
# =========================================================
upgrade_pkg() {
    local pkg="$1"
    if ask "  Upgrade '$pkg' to the latest available version?"; then
        case "$PKG_MGR" in
            apt)    sudo apt-get install --only-upgrade -y "$pkg" ;;
            dnf)    sudo dnf upgrade -y "$pkg" ;;
            yum)    sudo yum update -y "$pkg" ;;
            pacman) sudo pacman -S --noconfirm "$pkg" ;;
            zypper) sudo zypper update -y "$pkg" ;;
            *)      warn "Unknown package manager, cannot upgrade '$pkg'" ;;
        esac
        CHANGED=1
    fi
}

# =========================================================
# CHECK PACKAGE: installed version vs candidate/available
# =========================================================
check_package() {
    local pkg="$1"
    # Accept optional distro-specific alternative name
    local alt="${2:-}"

    local resolved="$pkg"

    # Resolve alternative package name per distro if provided
    if [[ -n "$alt" ]]; then
        case "$DISTRO_FAMILY" in
            fedora) resolved="$alt" ;;
            arch)   resolved="$alt" ;;
            suse)   resolved="$alt" ;;
        esac
    fi

    echo
    echo -e "${BLUE}--- $resolved ---${RESET}"

    case "$PKG_MGR" in
        apt)
            if dpkg -s "$resolved" >/dev/null 2>&1; then
                local installed candidate
                installed=$(dpkg-query -W -f='${Version}' "$resolved" 2>/dev/null)
                candidate=$(apt-cache policy "$resolved" 2>/dev/null | awk '/Candidate:/ {print $2}')
                ok "$resolved is installed"
                echo "    Installed : $installed"
                echo "    Candidate : ${candidate:-(unknown)}"
                if [[ -n "$candidate" && "$installed" != "$candidate" && "$candidate" != "(none)" ]]; then
                    warn "$resolved has an update available"
                    upgrade_pkg "$resolved"
                else
                    ok "$resolved is up to date"
                fi
            else
                warn "$resolved is NOT installed"
                install_pkg "$resolved"
            fi
            ;;

        dnf|yum)
            if rpm -q "$resolved" >/dev/null 2>&1; then
                local installed available
                installed=$(rpm -q --queryformat '%{VERSION}-%{RELEASE}' "$resolved" 2>/dev/null)
                available=$(dnf info "$resolved" 2>/dev/null | awk '/Available Packages/,0 {if (/Version/) print $3; if (/Release/) {print $3; exit}}' | paste -sd'-')
                ok "$resolved is installed"
                echo "    Installed : $installed"
                echo "    Available : ${available:-(up to date)}"
                if [[ -n "$available" && "$installed" != "$available" ]]; then
                    warn "$resolved may have an update"
                    upgrade_pkg "$resolved"
                else
                    ok "$resolved is up to date"
                fi
            else
                warn "$resolved is NOT installed"
                install_pkg "$resolved"
            fi
            ;;

        pacman)
            if pacman -Qi "$resolved" >/dev/null 2>&1; then
                local installed available
                installed=$(pacman -Qi "$resolved" 2>/dev/null | awk '/^Version/ {print $3}')
                available=$(pacman -Si "$resolved" 2>/dev/null | awk '/^Version/ {print $3}')
                ok "$resolved is installed"
                echo "    Installed : $installed"
                echo "    Available : ${available:-(unknown)}"
                if [[ -n "$available" && "$installed" != "$available" ]]; then
                    warn "$resolved has an update available"
                    upgrade_pkg "$resolved"
                else
                    ok "$resolved is up to date"
                fi
            else
                warn "$resolved is NOT installed"
                install_pkg "$resolved"
            fi
            ;;

        zypper)
            if rpm -q "$resolved" >/dev/null 2>&1; then
                local installed
                installed=$(rpm -q --queryformat '%{VERSION}' "$resolved" 2>/dev/null)
                ok "$resolved is installed ($installed)"
                ok "$resolved version noted (run zypper list-updates for details)"
            else
                warn "$resolved is NOT installed"
                install_pkg "$resolved"
            fi
            ;;

        *)
            warn "Cannot check package '$resolved': unknown package manager"
            ;;
    esac
}

# =========================================================
# PACKAGE NAME MAP PER DISTRO
# Each entry: [debian_name]="fedora_name:arch_name:suse_name"
# =========================================================
declare -A PKG_ALT=(
    [cpu-checker]="::"
    [qemu-system-x86]="qemu-kvm:qemu-full:qemu-x86_64"
    [qemu-utils]="qemu-img:qemu-tools:qemu-tools"
    [libvirt-daemon-system]="libvirt-daemon:libvirt:libvirt"
    [libvirt-clients]="libvirt-client:libvirt:libvirt-client"
    [virt-manager]="virt-manager:virt-manager:virt-manager"
    [virt-install]="virt-install:virt-install:virt-install"
    [ovmf]="edk2-ovmf:edk2-ovmf:ovmf"
    [virtualbox]="VirtualBox:virtualbox:virtualbox"
    [bridge-utils]="bridge-utils:bridge-utils:bridge-utils"
    [virtinst]="virt-install:virt-install:virt-install"
)

resolve_pkg_name() {
    local debian_name="$1"
    local alt="${PKG_ALT[$debian_name]:-::}"
    local fedora_name arch_name suse_name
    IFS=':' read -r fedora_name arch_name suse_name <<< "$alt"

    case "$DISTRO_FAMILY" in
        fedora) [[ -n "$fedora_name" ]] && echo "$fedora_name" || echo "$debian_name" ;;
        arch)   [[ -n "$arch_name"   ]] && echo "$arch_name"   || echo "$debian_name" ;;
        suse)   [[ -n "$suse_name"   ]] && echo "$suse_name"   || echo "$debian_name" ;;
        *)      echo "$debian_name" ;;
    esac
}

# =========================================================
# BINARY → PACKAGE MAPPING
# =========================================================
declare -A BIN_TO_PKG=(
    [virsh]="libvirt-clients"
    [virt-host-validate]="libvirt-clients"
    [qemu-system-x86_64]="qemu-system-x86"
    [qemu-img]="qemu-utils"
    [VBoxManage]="virtualbox"
    [kvm-ok]="cpu-checker"
    [bridge]="bridge-utils"
)

check_binary() {
    local bin="$1"
    local pkg_debian="${BIN_TO_PKG[$bin]:-}"
    local pkg

    [[ -n "$pkg_debian" ]] && pkg=$(resolve_pkg_name "$pkg_debian") || pkg=""

    if exists "$bin"; then
        ok "$bin is available"
        case "$bin" in
            virsh)              virsh version 2>/dev/null | head -n 1 ;;
            VBoxManage)         VBoxManage --version 2>/dev/null ;;
            qemu-system-x86_64) qemu-system-x86_64 --version 2>/dev/null | head -n 1 ;;
            virt-host-validate) info "(virt-host-validate will run in HOST VALIDATION section)" ;;
        esac
    else
        warn "$bin is missing"
        if [[ -n "$pkg" ]]; then
            if ask "  Install '$pkg' to provide '$bin'?"; then
                case "$PKG_MGR" in
                    apt)    sudo apt-get install -y "$pkg" ;;
                    dnf)    sudo dnf install -y "$pkg" ;;
                    yum)    sudo yum install -y "$pkg" ;;
                    pacman) sudo pacman -S --noconfirm "$pkg" ;;
                    zypper) sudo zypper install -y "$pkg" ;;
                esac
                CHANGED=1
            fi
        fi
    fi
}

# =========================================================
# POST-INSTALL: ENABLE SERVICES & FIX USER GROUPS
# =========================================================
post_install_setup() {
    section "POST-INSTALL: SERVICE ENABLEMENT & USER PERMISSIONS"

    local virt_services=(libvirtd virtlogd virtlockd)
    local virt_groups=(libvirt kvm vboxusers)

    echo
    info "Checking and enabling virtualization services..."

    for svc in "${virt_services[@]}"; do
        if systemctl list-unit-files 2>/dev/null | grep -q "^${svc}"; then
            local state
            state=$(systemctl is-active "$svc" 2>/dev/null)
            if [[ "$state" != "active" ]]; then
                warn "$svc is not active (state: $state)"
                if ask "  Enable and start '$svc'?"; then
                    sudo systemctl enable --now "$svc"
                    ok "$svc enabled and started"
                fi
            else
                ok "$svc is already active"
            fi
        fi
    done

    echo
    info "Checking group memberships for user: $CURRENT_USER"

    for grp in "${virt_groups[@]}"; do
        if getent group "$grp" >/dev/null 2>&1; then
            if id -nG "$CURRENT_USER" 2>/dev/null | grep -qw "$grp"; then
                ok "User '$CURRENT_USER' is already in group '$grp'"
            else
                warn "User '$CURRENT_USER' is NOT in group '$grp'"
                if ask "  Add '$CURRENT_USER' to group '$grp'?"; then
                    sudo usermod -aG "$grp" "$CURRENT_USER"
                    ok "Added '$CURRENT_USER' to '$grp' (re-login required to take effect)"
                fi
            fi
        fi
    done

    echo
    info "Checking /dev/kvm permissions..."
    if [[ -e /dev/kvm ]]; then
        local kvm_group
        kvm_group=$(stat -c '%G' /dev/kvm 2>/dev/null)
        ok "/dev/kvm exists (group: $kvm_group)"
        if ! id -nG "$CURRENT_USER" 2>/dev/null | grep -qw "$kvm_group"; then
            warn "User '$CURRENT_USER' may not have access to /dev/kvm"
            if ask "  Add '$CURRENT_USER' to group '$kvm_group'?"; then
                sudo usermod -aG "$kvm_group" "$CURRENT_USER"
                ok "Added '$CURRENT_USER' to '$kvm_group'"
            fi
        else
            ok "User '$CURRENT_USER' has access to /dev/kvm"
        fi
    else
        warn "/dev/kvm does not exist"
    fi
}

# =========================================================
# =========================================================
# SCRIPT ENTRY POINT
# =========================================================
# =========================================================

echo -e "\n${CYAN}=================================================${RESET}"
echo -e "${CYAN}  Linux Virtualization Diagnostic - v07${RESET}"
echo -e "${CYAN}  Running as: $(whoami) | User: $CURRENT_USER${RESET}"
echo -e "${CYAN}=================================================${RESET}"

# =========================================================
# DETECT DISTRO
# =========================================================
section "DISTRO & PACKAGE MANAGER DETECTION"

detect_pkg_manager

if [[ -f /etc/os-release ]]; then
    source /etc/os-release
    ok "Distro    : ${PRETTY_NAME:-unknown}"
fi

ok "Family    : $DISTRO_FAMILY"
ok "Pkg Mgr   : $PKG_MGR"

if [[ "$PKG_MGR" == "unknown" ]]; then
    fail "No supported package manager found. Package checks will be skipped."
fi

# =========================================================
# REFRESH INDEX (automatic, no prompt)
# =========================================================
section "PACKAGE INDEX REFRESH"

if [[ "$PKG_MGR" != "unknown" ]]; then
    refresh_package_index
    ok "Package index refreshed"
else
    warn "Skipped - no package manager"
fi

# =========================================================
# HOST INFORMATION
# =========================================================
section "HOST INFORMATION"

if exists hostnamectl; then
    hostnamectl 2>/dev/null
else
    warn "hostnamectl not available"
    uname -a
fi

echo
echo "Virtualization detection:"
if exists systemd-detect-virt; then
    VIRT_TYPE=$(systemd-detect-virt 2>/dev/null)
    if [[ "$VIRT_TYPE" == "none" ]]; then
        ok "Running on bare metal (no hypervisor detected)"
    else
        info "Running inside: $VIRT_TYPE"
    fi
else
    warn "systemd-detect-virt not available"
fi

# =========================================================
# CPU VIRTUALIZATION
# =========================================================
section "CPU VIRTUALIZATION"

if grep -Eq '(vmx|svm)' /proc/cpuinfo; then
    ok "CPU virtualization extensions detected"
    echo
    if exists lscpu; then
        lscpu | grep -i virtualization || true
        echo
        lscpu | grep -Ei 'model name|socket|core|thread|numa' || true
    fi
else
    fail "No CPU virtualization extensions found (vmx/svm missing)"
    warn "KVM will not function without hardware virtualization support"
fi

# =========================================================
# KERNEL MODULES
# =========================================================
section "KERNEL MODULES"

MODULES=(kvm kvm_amd kvm_intel vboxdrv vboxnetflt vboxnetadp)
FOUND_MODULE=0

for mod in "${MODULES[@]}"; do
    if lsmod | grep -q "^${mod}"; then
        ok "Loaded: $mod"
        FOUND_MODULE=1
    fi
done

if [[ "$FOUND_MODULE" -eq 0 ]]; then
    warn "No virtualization kernel modules currently loaded"
fi

echo
echo "Checking nested virtualization:"
for f in /sys/module/kvm_amd/parameters/nested /sys/module/kvm_intel/parameters/nested; do
    if [[ -f "$f" ]]; then
        val=$(cat "$f")
        if [[ "$val" == "1" || "$val" == "Y" ]]; then
            ok "Nested virtualization enabled ($f = $val)"
        else
            warn "Nested virtualization disabled ($f = $val)"
        fi
    fi
done

# =========================================================
# PACKAGE VERSION CHECKS
# =========================================================
section "PACKAGE VERSION CHECKS"

PACKAGES_DEBIAN=(
    cpu-checker
    qemu-system-x86
    qemu-utils
    libvirt-daemon-system
    libvirt-clients
    virt-manager
    virt-install
    ovmf
    virtualbox
    bridge-utils
)

for pkg_debian in "${PACKAGES_DEBIAN[@]}"; do
    pkg=$(resolve_pkg_name "$pkg_debian")
    check_package "$pkg"
done

# =========================================================
# BINARY VALIDATION
# =========================================================
section "BINARY TOOL VALIDATION"

echo
for bin in virsh virt-host-validate qemu-system-x86_64 qemu-img VBoxManage kvm-ok bridge; do
    check_binary "$bin"
done

# =========================================================
# POST-INSTALL SETUP (if anything was installed)
# =========================================================
if [[ "$CHANGED" -eq 1 ]]; then
    post_install_setup
else
    section "POST-INSTALL: SERVICE ENABLEMENT & USER PERMISSIONS"
    info "No new packages installed - running permission checks anyway"

    local_services=(libvirtd virtlogd virtlockd)
    local_groups=(libvirt kvm vboxusers)

    echo
    info "Checking group memberships for user: $CURRENT_USER"
    for grp in "${local_groups[@]}"; do
        if getent group "$grp" >/dev/null 2>&1; then
            if id -nG "$CURRENT_USER" 2>/dev/null | grep -qw "$grp"; then
                ok "User '$CURRENT_USER' is in group '$grp'"
            else
                warn "User '$CURRENT_USER' is NOT in group '$grp'"
                if ask "  Add '$CURRENT_USER' to group '$grp'?"; then
                    sudo usermod -aG "$grp" "$CURRENT_USER"
                    ok "Added - re-login for this to take effect"
                fi
            fi
        fi
    done

    echo
    info "Checking /dev/kvm permissions..."
    if [[ -e /dev/kvm ]]; then
        kvm_grp=$(stat -c '%G' /dev/kvm 2>/dev/null)
        ok "/dev/kvm exists (group: $kvm_grp)"
        if id -nG "$CURRENT_USER" 2>/dev/null | grep -qw "$kvm_grp"; then
            ok "User '$CURRENT_USER' has access to /dev/kvm"
        else
            warn "User '$CURRENT_USER' is NOT in group '$kvm_grp'"
            if ask "  Add '$CURRENT_USER' to '$kvm_grp'?"; then
                sudo usermod -aG "$kvm_grp" "$CURRENT_USER"
                ok "Added - re-login for this to take effect"
            fi
        fi
    else
        warn "/dev/kvm does not exist"
    fi
fi

# =========================================================
# RE-RUN PROMPT (if packages were installed/upgraded)
# =========================================================
if [[ "$CHANGED" -eq 1 ]]; then
    section "SYSTEM CHANGES DETECTED"
    warn "Packages were installed or upgraded during this run."
    if ask "Re-run full diagnostics with updated system state?"; then
        echo -e "${CYAN}Restarting...${RESET}"
        exec "$0"
    fi
fi

# =========================================================
# KVM STATUS
# =========================================================
section "KVM STATUS"

if exists kvm-ok; then
    kvm-ok
else
    warn "kvm-ok not available (cpu-checker not installed)"
    if [[ -e /dev/kvm ]]; then
        ok "/dev/kvm exists - KVM acceleration likely available"
    else
        fail "/dev/kvm does not exist"
    fi
fi

# =========================================================
# SYSTEMD SERVICES
# =========================================================
section "SYSTEMD SERVICES"

SERVICES=(libvirtd virtlogd virtlockd virtualbox)

for svc in "${SERVICES[@]}"; do
    if systemctl list-unit-files 2>/dev/null | grep -q "^${svc}"; then
        STATUS=$(systemctl is-active "$svc" 2>/dev/null)
        ENABLED=$(systemctl is-enabled "$svc" 2>/dev/null)

        echo
        echo -e "${BLUE}--- $svc ---${RESET}"

        # One-line summary first
        if [[ "$STATUS" == "active" ]]; then
            ok "$svc is active (enabled: $ENABLED)"
        else
            warn "$svc is installed but inactive (state: $STATUS, enabled: $ENABLED)"
        fi

        # Full systemctl status output (last 20 journal lines included)
        echo
        systemctl status "$svc" --no-pager --lines=20 2>/dev/null \
            | sed 's/^/  /'

        # Offer to start/enable if not active
        if [[ "$STATUS" != "active" ]]; then
            echo
            if ask "  Start and enable '$svc' now?"; then
                sudo systemctl enable --now "$svc"
                ok "$svc started and enabled"
                echo
                info "Updated status:"
                systemctl status "$svc" --no-pager --lines=5 2>/dev/null \
                    | sed 's/^/  /'
            fi
        fi

    else
        echo
        echo -e "${BLUE}--- $svc ---${RESET}"
        info "$svc unit not found (may not be installed)"
    fi
done

# =========================================================
# LIBVIRT CONNECTIONS & VMs
# =========================================================
section "LIBVIRT CONNECTIONS & VIRTUAL MACHINES"

if exists virsh; then
    echo
    echo -e "${CYAN}=== qemu:///system ===${RESET}"
    virsh -c qemu:///system list --all 2>/dev/null || warn "Cannot connect to qemu:///system"

    echo
    echo -e "${CYAN}=== qemu:///session ===${RESET}"
    virsh -c qemu:///session list --all 2>/dev/null || warn "Cannot connect to qemu:///session"
else
    warn "virsh not available - cannot list VMs"
fi

# =========================================================
# RUNNING VM PROCESSES
# =========================================================
section "RUNNING VM PROCESSES"

VM_PROCESSES=$(ps -ef | grep -Ei 'qemu-system|virtualboxvm|VBoxHeadless' | grep -v grep || true)

if [[ -n "$VM_PROCESSES" ]]; then
    ok "Active virtualization processes found:"
    echo
    echo "$VM_PROCESSES"
else
    info "No active QEMU or VirtualBox VM processes detected"
fi

# =========================================================
# VIRTUALBOX VMs
# =========================================================
section "VIRTUALBOX VIRTUAL MACHINES"

if exists VBoxManage; then
    echo
    echo -e "${CYAN}Registered VMs:${RESET}"
    VBoxManage list vms 2>/dev/null || warn "Could not list VMs"

    echo
    echo -e "${CYAN}Running VMs:${RESET}"
    VBoxManage list runningvms 2>/dev/null || info "No VMs currently running"
else
    warn "VBoxManage not available - VirtualBox may not be installed"
fi

# =========================================================
# NETWORKING
# =========================================================
section "NETWORKING"

echo
echo -e "${CYAN}Network Interfaces:${RESET}"
ip -brief addr

echo
echo -e "${CYAN}Bridge Interfaces:${RESET}"
if exists bridge; then
    bridge link 2>/dev/null || info "No bridge interfaces configured"
else
    warn "bridge utility not available (install bridge-utils)"
    ip link show type bridge 2>/dev/null || true
fi

echo
echo -e "${CYAN}Routing Table:${RESET}"
ip route

# =========================================================
# LIBVIRT NETWORKS
# =========================================================
section "LIBVIRT NETWORKS"

if exists virsh; then
    echo
    virsh net-list --all 2>/dev/null || warn "Cannot query libvirt networks"
else
    warn "virsh not available"
fi

# =========================================================
# STORAGE POOLS
# =========================================================
section "LIBVIRT STORAGE POOLS"

if exists virsh; then
    echo
    virsh pool-list --all 2>/dev/null || warn "Cannot query storage pools"
else
    warn "virsh not available"
fi

# =========================================================
# VM DISK IMAGE DISCOVERY
# =========================================================
section "VM DISK IMAGE DISCOVERY"

echo "Searching for VM disk images (qcow2, img, vdi, vmdk)..."
echo

SEARCH_DIRS=(/var/lib/libvirt "$HOME")
[[ -d /var/lib/vbox ]] && SEARCH_DIRS+=(/var/lib/vbox)
[[ -d /opt/VirtualBox ]] && SEARCH_DIRS+=(/opt/VirtualBox)

find "${SEARCH_DIRS[@]}" \
    -type f \
    \( -iname "*.qcow2" -o -iname "*.img" -o -iname "*.vdi" -o -iname "*.vmdk" \) \
    2>/dev/null | sort

# =========================================================
# IOMMU STATUS
# =========================================================
section "IOMMU STATUS"

echo
echo -e "${CYAN}IOMMU dmesg entries:${RESET}"
if sudo -n true 2>/dev/null; then
    sudo dmesg | grep -Ei 'iommu|amd-vi|intel-iommu|ivrs' || warn "No IOMMU messages found in dmesg"
else
    warn "Run script with sudo for full IOMMU diagnostics"
fi

echo
echo -e "${CYAN}IOMMU Groups:${RESET}"
if [[ -d /sys/kernel/iommu_groups ]]; then
    GROUP_COUNT=$(find /sys/kernel/iommu_groups/ -maxdepth 1 -mindepth 1 -type d 2>/dev/null | wc -l)
    ok "Found $GROUP_COUNT IOMMU groups"
    echo
    find /sys/kernel/iommu_groups/ -type l 2>/dev/null | sort -V
else
    warn "IOMMU groups not found - IOMMU may be disabled in BIOS/UEFI or kernel"
fi

# =========================================================
# HUGEPAGES
# =========================================================
section "HUGEPAGES"

if [[ -f /proc/meminfo ]]; then
    echo
    grep -i huge /proc/meminfo || info "No hugepage info found"
fi

# =========================================================
# VERSIONS SUMMARY
# =========================================================
section "VERSION SUMMARY"

echo
echo -e "${CYAN}QEMU:${RESET}"
if exists qemu-system-x86_64; then
    qemu-system-x86_64 --version
else
    warn "QEMU not installed"
fi

echo
echo -e "${CYAN}Libvirt:${RESET}"
if exists virsh; then
    virsh version
else
    warn "libvirt not installed"
fi

echo
echo -e "${CYAN}VirtualBox:${RESET}"
if exists VBoxManage; then
    VBoxManage --version
else
    warn "VirtualBox not installed"
fi

# =========================================================
# HOST VALIDATION
# =========================================================
section "HOST VALIDATION (virt-host-validate)"

if exists virt-host-validate; then
    virt-host-validate
else
    warn "virt-host-validate not available"
    info "It is provided by libvirt-clients (Debian/Ubuntu) or libvirt-client (Fedora)"
fi

# =========================================================
# FINAL SUMMARY
# =========================================================
section "FINAL SUMMARY"

echo
echo -e "${GREEN}Diagnostics complete.${RESET}"
echo
echo -e "${CYAN}System:${RESET}        ${PRETTY_NAME:-unknown}"
echo -e "${CYAN}Kernel:${RESET}        $(uname -r)"
echo -e "${CYAN}Distro family:${RESET} $DISTRO_FAMILY"
echo -e "${CYAN}Package mgr:${RESET}   $PKG_MGR"
echo -e "${CYAN}Current user:${RESET}  $CURRENT_USER"

echo
echo -e "${MAGENTA}Recommended advanced checks (not covered by this script):${RESET}"
echo "  - GPU / PCIe passthrough (VFIO binding)"
echo "  - HugePages configuration for RAM performance"
echo "  - CPU pinning and NUMA topology"
echo "  - SR-IOV (for supported NICs/GPUs)"
echo "  - Nested virtualization (if needed)"
echo "  - SPICE / VirtIO driver optimization"
echo "  - VM autostart configuration"
echo "  - Snapshot and backup policies"

echo
echo -e "${GREEN}Done.${RESET}"
