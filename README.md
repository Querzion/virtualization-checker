# 🖥️ virtualization-checker

A comprehensive Linux virtualization environment diagnostic script.  
Checks your KVM/QEMU/Libvirt/VirtualBox stack, compares installed vs available package versions, offers to install or upgrade missing components, fixes user group permissions, and outputs a full system state report — all in one run.

**Distro-agnostic:** works on Debian, Ubuntu, Fedora, Arch, openSUSE, and derivatives.

---

## Features

- Detects your package manager automatically (`apt`, `dnf`, `pacman`, `zypper`)
- Refreshes package index on startup — no prompt needed, you already consented by running it
- Prompts before every install or upgrade — nothing happens behind your back
- Checks installed vs candidate/available version for every virtualization package
- Validates all required binaries are present and maps them to their correct packages
- Enables services and adds your user to the right groups (`libvirt`, `kvm`, `vboxusers`) after installs
- Checks `/dev/kvm` permissions for the actual logged-in user (not root)
- Full diagnostic output: VMs, networks, storage pools, disk images, IOMMU groups, hugepages, host validation
- Re-run prompt if packages were changed, so diagnostics reflect the updated state
- Never strips output — everything from CPU flags to `virt-host-validate` is always shown

---

## Supported Distros

| Distro Family | Package Manager | Minimum |
|---|---|---|
| Debian / Ubuntu | `apt` | Ubuntu 24.04+, Debian 12+ |
| Fedora / RHEL / CentOS | `dnf` / `yum` | Fedora 40+ |
| Arch | `pacman` | Arch, CachyOS, Manjaro |
| openSUSE | `zypper` | Tumbleweed |

| Tested On |
|---|
| PikaOS 4 |

---

## Usage

```bash
chmod +x virtualization-checker.version.07.sh
sudo ./virtualization-checker.version.07.sh
```

> The script must be run with `sudo` for full access to `dmesg`, IOMMU data, service management, and group modifications. The actual logged-in user is detected from `$SUDO_USER` so group assignments always target the right account.

---

## What Gets Checked

| Section | What It Does |
|---|---|
| Distro Detection | Identifies OS family and selects the right package manager |
| Package Index Refresh | Runs `apt update` / `pacman -Sy` / etc. silently on startup |
| Host Information | `hostnamectl`, kernel, firmware, hardware vendor |
| Virtualization Detection | `systemd-detect-virt` — bare metal vs nested |
| CPU Virtualization | Checks for `vmx` (Intel VT-x) or `svm` (AMD-V) in `/proc/cpuinfo` |
| Kernel Modules | `kvm`, `kvm_amd`, `kvm_intel`, `vboxdrv`, and friends |
| Nested Virtualization | Reads `/sys/module/kvm_*/parameters/nested` |
| Package Version Checks | Installed vs candidate for all virt packages, with upgrade prompts |
| Binary Validation | Confirms each tool binary exists, maps missing ones to their packages |
| Post-Install Permissions | Adds user to `libvirt`, `kvm`, `vboxusers`; checks `/dev/kvm` |
| KVM Status | `kvm-ok` check + `/dev/kvm` presence |
| Systemd Services | Active/enabled state of `libvirtd`, `virtlogd`, `virtlockd`, `virtualbox` |
| Libvirt VMs | `virsh list --all` on both `qemu:///system` and `qemu:///session` |
| Running VM Processes | Live `ps` check for QEMU and VirtualBox processes |
| VirtualBox VMs | `VBoxManage list vms` and `list runningvms` |
| Networking | All interfaces, bridges, and routing table |
| Libvirt Networks | `virsh net-list --all` |
| Storage Pools | `virsh pool-list --all` |
| Disk Image Discovery | Finds all `.qcow2`, `.img`, `.vdi`, `.vmdk` under home and libvirt dirs |
| IOMMU Status | `dmesg` IOMMU entries + full IOMMU group listing |
| Hugepages | Reports hugepage config from `/proc/meminfo` |
| Version Summary | QEMU, libvirt, VirtualBox version output |
| Host Validation | Full `virt-host-validate` PASS/WARN/FAIL report |

---

## Mock Output

Below is an example of what a typical run looks like on a healthy KVM/QEMU system.

```
=================================================
  Linux Virtualization Diagnostic - v07
  Running as: root | User: querzion
=================================================

=================================================
  DISTRO & PACKAGE MANAGER DETECTION
=================================================
[OK]   Distro    : PikaOS 4
[OK]   Family    : debian
[OK]   Pkg Mgr   : apt

=================================================
  PACKAGE INDEX REFRESH
=================================================
[INFO] Refreshing package index...
[OK]   Package index refreshed

=================================================
  HOST INFORMATION
=================================================
 Static hostname: pika
       Icon name: computer-desktop
         Chassis: desktop 🖥
Operating System: PikaOS 4
          Kernel: Linux 7.0.0-pikaos
    Architecture: x86-64
 Hardware Vendor: ASUS
  Hardware Model: PRIME X670-P WIFI
Firmware Version: 3287
   Firmware Date: Sat 2025-09-20

Virtualization detection:
[OK]   Running on bare metal (no hypervisor detected)

=================================================
  CPU VIRTUALIZATION
=================================================
[OK]   CPU virtualization extensions detected

Virtualization:   AMD-V
Model name:       AMD Ryzen 9 7950X 16-Core Processor
Socket(s):        1
Core(s) per socket: 16
Thread(s) per core: 2

=================================================
  KERNEL MODULES
=================================================
[OK]   Loaded: kvm
[OK]   Loaded: kvm_amd
[OK]   Loaded: vboxdrv
[OK]   Loaded: vboxnetflt
[OK]   Loaded: vboxnetadp

Checking nested virtualization:
[OK]   Nested virtualization enabled (/sys/module/kvm_amd/parameters/nested = 1)

=================================================
  PACKAGE VERSION CHECKS
=================================================

--- cpu-checker ---
[OK]   cpu-checker is installed
      Installed : 0.7-1.4
      Candidate : 0.7-1.4
[OK]   cpu-checker is up to date

--- qemu-system-x86 ---
[OK]   qemu-system-x86 is installed
      Installed : 1:10.1.2+ds-1
      Candidate : 1:10.1.2+ds-1
[OK]   qemu-system-x86 is up to date

--- qemu-utils ---
[OK]   qemu-utils is installed
      Installed : 1:10.1.2+ds-1
      Candidate : 1:10.1.2+ds-1
[OK]   qemu-utils is up to date

--- libvirt-daemon-system ---
[OK]   libvirt-daemon-system is installed
      Installed : 12.0.0-1
      Candidate : 12.0.0-1
[OK]   libvirt-daemon-system is up to date

--- libvirt-clients ---
[OK]   libvirt-clients is installed
      Installed : 12.0.0-1
      Candidate : 12.0.0-1
[OK]   libvirt-clients is up to date

--- virt-manager ---
[OK]   virt-manager is installed
      Installed : 1:5.0.0-5
      Candidate : 1:5.0.0-5
[OK]   virt-manager is up to date

--- virt-install ---
[OK]   virt-install is installed
      Installed : 1:5.0.0-5
      Candidate : 1:5.0.0-5
[OK]   virt-install is up to date

--- ovmf ---
[OK]   ovmf is installed
      Installed : 2024.11-5
      Candidate : 2024.11-5
[OK]   ovmf is up to date

--- virtualbox ---
[OK]   virtualbox is installed
      Installed : 7.1.12-dfsg-2
      Candidate : 7.1.12-dfsg-2
[OK]   virtualbox is up to date

--- bridge-utils ---
[WARN] bridge-utils is NOT installed
       Install 'bridge-utils'? [y/n]: y
       ... installing ...
[OK]   bridge-utils installed

=================================================
  BINARY TOOL VALIDATION
=================================================
[OK]   virsh is available
       Compiled against library: libvirt 12.0.0
[OK]   virt-host-validate is available
[INFO] (virt-host-validate will run in HOST VALIDATION section)
[OK]   qemu-system-x86_64 is available
       QEMU emulator version 10.1.2 (Debian 1:10.1.2+ds-1)
[OK]   qemu-img is available
[OK]   VBoxManage is available
       7.1.12_Debianr169651
[OK]   kvm-ok is available
[OK]   bridge is available

=================================================
  POST-INSTALL: SERVICE ENABLEMENT & USER PERMISSIONS
=================================================
[INFO] Checking and enabling virtualization services...
[OK]   libvirtd is already active
[OK]   virtlogd is already active
[OK]   virtlockd is already active

[INFO] Checking group memberships for user: querzion
[OK]   User 'querzion' is in group 'libvirt'
[OK]   User 'querzion' is in group 'kvm'
[WARN] User 'querzion' is NOT in group 'vboxusers'
       Add 'querzion' to group 'vboxusers'? [y/n]: y
[OK]   Added - re-login for this to take effect

[INFO] Checking /dev/kvm permissions...
[OK]   /dev/kvm exists (group: kvm)
[OK]   User 'querzion' has access to /dev/kvm

=================================================
  KVM STATUS
=================================================
INFO: /dev/kvm exists
KVM acceleration can be used

=================================================
  SYSTEMD SERVICES
=================================================

--- libvirtd ---
[OK]   libvirtd is active (enabled: enabled)

  ● libvirtd.service - Virtualization daemon
       Loaded: loaded (/usr/lib/systemd/system/libvirtd.service; enabled; preset: enabled)
       Active: active (running) since Fri 2026-04-25 09:14:32 CEST; 17h ago
  TriggeredBy: ● libvirtd-ro.socket
               ● libvirtd-admin.socket
               ● libvirtd.socket
         Docs: man:libvirtd(8)
               https://libvirt.org
     Main PID: 1234 (libvirtd)
        Tasks: 21 (limit: 32768)
       Memory: 87.4M
          CPU: 4.231s
       CGroup: /system.slice/libvirtd.service
               └─1234 /usr/sbin/libvirtd --timeout 120

  Apr 25 09:14:32 pika libvirtd[1234]: libvirt version: 12.0.0
  Apr 25 09:14:32 pika libvirtd[1234]: hostname: pika
  Apr 25 09:14:33 pika libvirtd[1234]: socket: /run/libvirt/libvirt-sock
  Apr 25 09:14:33 pika libvirtd[1234]: Registering plugin for: QEMU

--- virtlogd ---
[OK]   virtlogd is active (enabled: enabled)

  ● virtlogd.service - Virtual machine log manager
       Loaded: loaded (/usr/lib/systemd/system/virtlogd.service; enabled; preset: enabled)
       Active: active (running) since Fri 2026-04-25 09:14:33 CEST; 17h ago
  TriggeredBy: ● virtlogd.socket
     Main PID: 1289 (virtlogd)
        Tasks: 2 (limit: 32768)
       Memory: 1.2M
          CPU: 0.043s
       CGroup: /system.slice/virtlogd.service
               └─1289 /usr/sbin/virtlogd

  Apr 25 09:14:33 pika virtlogd[1289]: virtlogd: started

--- virtlockd ---
[OK]   virtlockd is active (enabled: enabled)

  ● virtlockd.service - Virtual machine lock manager
       Loaded: loaded (/usr/lib/systemd/system/virtlockd.service; enabled; preset: enabled)
       Active: active (running) since Fri 2026-04-25 09:14:33 CEST; 17h ago
  TriggeredBy: ● virtlockd.socket
     Main PID: 1290 (virtlockd)
        Tasks: 2 (limit: 32768)
       Memory: 0.9M
          CPU: 0.031s
       CGroup: /system.slice/virtlockd.service
               └─1290 /usr/sbin/virtlockd

  Apr 25 09:14:33 pika virtlockd[1290]: virtlockd: started

--- virtualbox ---
[OK]   virtualbox is active (enabled: enabled)

  ● virtualbox.service - LSB: VirtualBox Linux kernel module
       Loaded: loaded (/etc/init.d/virtualbox; generated)
       Active: active (exited) since Fri 2026-04-25 09:14:35 CEST; 17h ago
         Docs: man:systemd-sysv-generator(8)
        Tasks: 0 (limit: 32768)
       Memory: 0B
          CPU: 391ms
       CGroup: /system.slice/virtualbox.service

  Apr 25 09:14:35 pika systemd[1]: Starting LSB: VirtualBox Linux kernel module...
  Apr 25 09:14:35 pika virtualbox[1301]: Loading VirtualBox kernel modules...done.
  Apr 25 09:14:35 pika systemd[1]: Started LSB: VirtualBox Linux kernel module.

=================================================
  LIBVIRT CONNECTIONS & VIRTUAL MACHINES
=================================================

=== qemu:///system ===
 Id   Name           State
-------------------------------
 14   Ubuntu-Bots    running
 -    PikaOS-NIRI    shut off
 -    Arch-Testing   shut off

=== qemu:///session ===
 Id   Name           State
-------------------------------
 14   Ubuntu-Bots    running

=================================================
  RUNNING VM PROCESSES
=================================================
[OK]   Active virtualization processes found:

libvirt+  678086  1  0 Apr25 ?  00:11:07 /usr/bin/qemu-system-x86_64 \
  -name guest=Ubuntu-Bots,debug-threads=on \
  -accel kvm -cpu host,migratable=on \
  -m size=4194304k -smp 2,sockets=2,cores=1,threads=1 \
  -machine pc-q35-9.1 ...

=================================================
  VIRTUALBOX VIRTUAL MACHINES
=================================================

Registered VMs:
"WinDev2501Eval" {a1b2c3d4-e5f6-7890-abcd-ef1234567890}

Running VMs:
(none)

=================================================
  NETWORKING
=================================================

Network Interfaces:
lo               UNKNOWN   127.0.0.1/8 ::1/128
eno1             UP        192.168.0.3/24
wlan0            DOWN
tailscale0       UNKNOWN   100.118.111.12/32
virbr0           UP        192.168.122.1/24
vnet13           UNKNOWN   fe80::fc54:ff:fe0e:5fd4/64

Bridge Interfaces:
20: vnet13: <BROADCAST,MULTICAST,UP,LOWER_UP> mtu 1500 master virbr0 state forwarding

Routing Table:
default via 192.168.0.1 dev eno1 proto dhcp src 192.168.0.3 metric 100
192.168.0.0/24 dev eno1 proto kernel scope link src 192.168.0.3 metric 100
192.168.122.0/24 dev virbr0 proto kernel scope link src 192.168.122.1

=================================================
  LIBVIRT NETWORKS
=================================================

 Name      State    Autostart   Persistent
--------------------------------------------
 default   active   yes         yes

=================================================
  LIBVIRT STORAGE POOLS
=================================================

 Name      State    Autostart
-------------------------------
 default   active   yes
 isos      active   yes

=================================================
  VM DISK IMAGE DISCOVERY
=================================================
Searching for VM disk images (qcow2, img, vdi, vmdk)...

/var/lib/libvirt/images/Ubuntu_20.04_LTS_BOTS-VM.qcow2
/var/lib/libvirt/images/2026-KDE_ARCH.qcow2
/var/lib/libvirt/images/2026-KDE_CACHYOS.qcow2
/var/lib/libvirt/images/2026-KDE_FEDORA.qcow2
/var/lib/libvirt/images/2026-KDE_UBUNTU.qcow2
/var/lib/libvirt/images/2026-GNOME_ARCH.qcow2
/var/lib/libvirt/images/2026-GNOME_FEDORA.qcow2
/var/lib/libvirt/images/2026-HYPRLAND_ARCH.qcow2
/var/lib/libvirt/images/2026-NIRI_ARCH.qcow2
/var/lib/libvirt/images/2026-COSMIC_POPOS.qcow2
/var/lib/libvirt/images/2026-XFCE_ARCH.qcow2
/var/lib/libvirt/images/2026-CINNAMON_MINT.qcow2

=================================================
  IOMMU STATUS
=================================================

IOMMU dmesg entries:
[163723.214879] AMD-Vi: Virtual APIC enabled
[163723.263853] AMD-Vi: Virtual APIC enabled
[164826.805411] AMD-Vi: Virtual APIC enabled

IOMMU Groups:
[OK]   Found 32 IOMMU groups

/sys/kernel/iommu_groups/0/devices/0000:00:01.0
/sys/kernel/iommu_groups/1/devices/0000:00:01.1
/sys/kernel/iommu_groups/2/devices/0000:00:01.2
/sys/kernel/iommu_groups/3/devices/0000:00:02.0
...
/sys/kernel/iommu_groups/31/devices/0000:16:00.0

=================================================
  HUGEPAGES
=================================================

HugePages_Total:       0
HugePages_Free:        0
HugePages_Rsvd:        0
HugePages_Surp:        0
Hugepagesize:       2048 kB
Hugetlb:               0 kB

=================================================
  VERSION SUMMARY
=================================================

QEMU:
QEMU emulator version 10.1.2 (Debian 1:10.1.2+ds-1)
Copyright (c) 2003-2025 Fabrice Bellard and the QEMU Project developers

Libvirt:
Compiled against library: libvirt 12.0.0
Using library: libvirt 12.0.0
Using API: QEMU 12.0.0
Running hypervisor: QEMU 10.1.2

VirtualBox:
7.1.12_Debianr169651

=================================================
  HOST VALIDATION (virt-host-validate)
=================================================
  QEMU: Checking for hardware virtualization                 : PASS (SVM)
  QEMU: Checking if device '/dev/kvm' exists                 : PASS
  QEMU: Checking if device '/dev/kvm' is accessible          : PASS
  QEMU: Checking if device '/dev/vhost-net' exists           : PASS
  QEMU: Checking if device '/dev/net/tun' exists             : PASS
  QEMU: Checking for cgroup 'cpu' controller support         : PASS
  QEMU: Checking for cgroup 'cpuacct' controller support     : PASS
  QEMU: Checking for cgroup 'cpuset' controller support      : PASS
  QEMU: Checking for cgroup 'memory' controller support      : PASS
  QEMU: Checking for cgroup 'devices' controller support     : PASS
  QEMU: Checking for cgroup 'blkio' controller support       : PASS
  QEMU: Checking for device assignment IOMMU support         : PASS (IVRS)
  QEMU: Checking if IOMMU is enabled by kernel               : PASS
  QEMU: Checking for secure guest support                    : WARN (None of SEV, SEV-ES, SEV-SNP, TDX available)
   LXC: Checking for Linux >= 2.6.26                         : PASS
   LXC: Checking for namespace 'ipc'                         : PASS
   LXC: Checking for namespace 'mnt'                         : PASS
   LXC: Checking for namespace 'pid'                         : PASS
   LXC: Checking for namespace 'uts'                         : PASS
   LXC: Checking for namespace 'net'                         : PASS
   LXC: Checking for namespace 'user'                        : PASS
   LXC: Checking for cgroup 'freezer' controller support     : FAIL (Enable 'freezer' in kernel Kconfig)
   LXC: Checking for cgroup 'blkio' controller support       : PASS
   LXC: Checking if device '/sys/fs/fuse/connections' exists : PASS

=================================================
  FINAL SUMMARY
=================================================

Diagnostics complete.

System:        PikaOS 4
Kernel:        7.0.0-pikaos
Distro family: debian
Package mgr:   apt
Current user:  querzion

Recommended advanced checks (not covered by this script):
  - GPU / PCIe passthrough (VFIO binding)
  - HugePages configuration for RAM performance
  - CPU pinning and NUMA topology
  - SR-IOV (for supported NICs/GPUs)
  - Nested virtualization (if needed)
  - SPICE / VirtIO driver optimization
  - VM autostart configuration
  - Snapshot and backup policies

Done.
```

---

## Notes

**`systemd-detect-virt` reports `none`** — this is correct and expected when running on bare metal. It means no hypervisor is wrapping your system, which is exactly what you want for a KVM host.

**`virt-host-validate` LXC freezer FAIL** — this is a cosmetic failure on modern kernels using cgroup v2. It does not affect QEMU/KVM functionality at all and can be safely ignored unless you specifically intend to use LXC containers.

**`virt-host-validate` secure guest WARN** — SEV/TDX are AMD/Intel confidential computing features for encrypted VM memory. Unless you need encrypted guest RAM, this warning is irrelevant.

**Group changes require re-login** — if the script adds your user to `libvirt`, `kvm`, or `vboxusers`, you need to log out and back in (or run `newgrp libvirt`) for the new group membership to be active in your session.

**Running with sudo** — always required. The script uses `$SUDO_USER` internally to ensure group assignments target your real user account rather than root.

---

## Script Versions

| Version | Description |
|---|---|
| v01 | Initial diagnostic script — full output, read-only, no package management |
| v02 | Added interactive package checks with install/upgrade prompts |
| v03 | Moved package audit to top, added re-run logic after changes |
| v04 | Added binary→package mapping; output accidentally reduced |
| v05 | System state snapshot added; output further reduced (regression) |
| v06 | Full rewrite — distro-agnostic, all output restored, permissions handling |
| v07 | Added full `systemctl status` output per service with 20 journal lines; re-shows 5-line status after starting an inactive service |

---

## License

MIT — do whatever you want with it.
