# One-Click Single GPU Passthrough

[Türkçe](README.md) · **English**

You have **one** graphics card, and both Linux and a virtual machine want it. This repo makes them take turns without a fight: one click in the menu and the VM has the card. Shut the VM down and Linux has it back. No reboot, and definitely no screwdriver.

![Round-trip diagram: the Linux desktop closes and the card moves to the VM; when the VM shuts down the PC sleeps for 8 seconds, the card is cleaned and the Linux desktop returns](gorsel/sema.en.svg)

> [!WARNING]
> This setup has been tested on **one computer only** (Ryzen 3 3300X, RX 6600, A520M-A PRO, CachyOS). The scripts here are a generalised copy of the setup that works on that machine. The copy itself has completed **two real round trips** on that same computer (one with macOS, one with Windows 11), both without a reboot; it has never been tried on other hardware. Details: [What was tested, what was not](#-what-was-tested-what-was-not)

## 📚 Contents

1. [What does it actually do?](#-what-does-it-actually-do)
2. [What was tested, what was not](#-what-was-tested-what-was-not)
3. [The five-minute glossary](#-the-five-minute-glossary)
4. [What do I need?](#-what-do-i-need)
5. [Step-by-step setup](#-step-by-step-setup)
6. [Everyday use](#-everyday-use)
7. [Black screen recovery](#-black-screen-recovery)
8. [Common errors and fixes](#-common-errors-and-fixes)
9. [Known issues](#-known-issues)
10. [Example: macOS](#-example-macos)
11. [Example: Windows 11 and a second VM](#-example-windows-11-and-a-second-vm)
12. [Undo](#-undo)
13. [What does each file do?](#-what-does-each-file-do)
14. [License and responsibility](#-license-and-responsibility)

## 🎯 What does it actually do?

Think of the graphics card as the only TV remote in the house. Two people cannot hold it at once, and the real trick is getting it back without drama.

**Going**

1. You click the menu shortcut; it warns you first.
2. The Linux desktop closes and the card is released from its Linux driver.
3. The VM starts with the real graphics card. Your monitor now shows the VM.

**Coming back**

1. You shut the VM down from its own menu.
2. The PC sleeps for about 8 seconds and wakes itself up. It is not broken, it is napping: the card loses power and forgets everything the other system left behind.
3. The Linux login screen appears.

That nap is the key idea of this repo. Some AMD cards crash the Linux driver if they come back from a VM uncleaned. On our card the other reset methods did not work; sleep did.

## 🔬 What was tested, what was not

| Topic | Status |
|---|---|
| The original setup, with macOS Sequoia 15 | 10 real switches. On the first 2 returns the card did not come back and Linux rebooted itself cleanly. After the sleep step was added, 8 out of 8 returns finished without a reboot |
| The generalised scripts in this repo | 40 switch scenarios and 15 watchdog scenarios pass on a fake system. **2 real round trips** were made on the same computer; see the next two rows. The watchdog's recovery paths have **not been tested** in a real failure |
| macOS Sequoia 15 with this repo | **Tested: 1 real round trip.** No reboot, and the desktop was back about 17 seconds after the VM shut down. Since then only the NVRAM backup step of the switch script has changed; the new version ran in the Windows switch |
| Windows 11 with this repo | **Tested: 1 real round trip**, installed side by side as a second VM. No reboot, the desktop was back in about 19 seconds, and there were no graphics card errors in the log |
| Resizable BAR inside Windows | **Confirmed with the original setup:** on 2026-12-29 the user saw it enabled inside Windows 11 and used it without problems. In the 2026-12-30 switch with the version in this repo the VM was again given the full 8 GB window, but it was **not separately checked** from inside Windows. The steps that resize the window are the same in both versions; the only difference is the starting setting: the original setup tried the full size by itself, while this repo starts at 256 MB and waits for the `bar tam` command |
| `kur.sh` and `kaldir.sh` | Install, backup and undo were tested in a fake root folder. `kur.sh` was used on one real system, side by side for two VMs; `kaldir.sh` has **not been run on a real system** |
| `makine_uret.py` | Its output matches the libvirt schema. **No VM was started from it**; the real tests used GPU VMs that already existed |
| AMD cards other than the RX 6600 | **Untested** |
| NVIDIA and Intel graphics cards | **Unsupported and untested**; the scripts are written for `amdgpu` |
| Intel CPUs | **Untested** |
| Distributions other than CachyOS | **Untested** |

The tested computer:

| Part | Model |
|---|---|
| CPU | AMD Ryzen 3 3300X |
| Graphics card | AMD Radeon RX 6600 (Navi 23, `1002:73ff`) |
| Motherboard | A520M-A PRO |
| Memory | 16 GB |
| System | CachyOS (Arch-based), KDE Plasma |

## 📖 The five-minute glossary

| Term | In short |
|---|---|
| **Virtual machine** (VM, guest) | A second computer running inside your computer |
| **GPU passthrough** | Giving the real graphics card to a VM. "Single GPU" means giving away the only one you have |
| **libvirt, QEMU, `virsh`** | The tools that manage, run and control VMs |
| **PCI address** | The card's house number on the motherboard, such as `0000:0a:00.0` |
| **IOMMU group** | Devices that must be handed over together. Like very close neighbours: move one and the rest come along |
| **vfio-pci** | The driver that takes a device from Linux and prepares it for a VM |
| **BAR / Resizable BAR** | The window through which the CPU sees the card's memory. Resizable BAR makes this window bigger. The VM starts with a small window on purpose; [you can switch to full size later](#-example-windows-11-and-a-second-vm) |
| **S3 / deep sleep** | Sleep in which only the memory stays powered. This is what cleans the card |
| **Hook** | A script that libvirt runs when a VM starts and stops |

## 🧰 What do I need?

- A computer with virtualization and IOMMU enabled in the BIOS
- An AMD graphics card that uses the `amdgpu` driver
- Working S3 sleep and wake by clock
- libvirt, QEMU, Python 3, `rtcwake`, `fuser`; `kdialog` or `zenity` for the dialogs
- A VM that already **works in a window**
- Strongly recommended: SSH access from another computer or a phone. It is your best friend when the screen is black

Packages on Arch and CachyOS:

```bash
sudo pacman -S --needed libvirt qemu-desktop edk2-ovmf virt-manager dnsmasq psmisc
sudo systemctl enable --now libvirtd.service
sudo usermod -aG libvirt "$USER"    # then log out and back in
```

## 🪜 Step-by-step setup

The order matters. Every step ends with a **Did it work?** check; do not move on until it passes.

Script and file names are Turkish, but you only need a few: `denetle` = check, `kur` = install, `kaldir` = uninstall, `ayar` = settings. The tools you run by hand speak English on non-Turkish systems. The switch log, the messages from `gecis.sh` and the warning dialog are Turkish; the [error table](#-common-errors-and-fixes) translates the important ones.

### Step 1: Is this computer suitable?

```bash
git clone https://github.com/KZLTRK/one-click-single-gpu-passthrough.git
cd one-click-single-gpu-passthrough
./denetle.sh --en
```

This script only reads. It changes nothing.

**Did it work?** The last line should say "no blockers". Every `[X]` line tells you what to do about it.

### Step 2: Does it sleep and wake up by itself?

The return trip depends on this, so test it first. Save your work, then run:

```bash
sudo rtcwake -m mem -s 20
```

Wait without touching the keyboard or mouse.

**Did it work?** The PC should sleep and wake up **by itself** after about 20 seconds. If it does not wake, or the picture does not return, stop here and fix the S3 and RTC wake settings in the BIOS first.

### Step 3: Set up the VM in a window

Create a VM with UEFI (OVMF) and Q35 in `virt-manager`. In this example it is called `ornek` ("example"). Install its operating system and shut it down cleanly once.

**Did it work?** The VM should start in a window, reach the internet and shut down from its own menu. This command should print `shut off`:

```bash
virsh -c qemu:///system domstate ornek
```

### Step 4: Find the addresses

```bash
./denetle.sh --en --ayar ornek > ayar.conf
```

The script finds the PCI addresses for you. To compare with your own eyes:

```bash
lspci -nn | grep -Ei 'vga|audio|usb'
```

Then open `ayar.conf` and fill in the empty lines:

| Line | What to write |
|---|---|
| `DOSYALAR` | The VM's disk file. Separate several files with spaces |
| `NVRAM` | The path printed by `virsh -c qemu:///system dumpxml --inactive ornek \| grep nvram` |
| `GEREKEN_MB` | Memory (MB) of the VM that gets the card + 700. The drafted number matches its current memory; if you change one, change the other |
| `SERVISLER` | Background services that use the card, such as `lactd`. Leave empty if none |
| `EK_AYGITLAR` | USB and audio devices to hand over whole. Remove any you want to keep |
| `DONUS_KOMUTU` | Optional: your own command, run as root after the return. Leave empty if you do not need it |

**Did it work?** The `GPU=` address should match your graphics card in the `lspci` output (with `0000:` in front). Your keyboard and mouse must be plugged into a USB controller listed in `EK_AYGITLAR` or `USB_TEKTEK`; otherwise you will have no keyboard in the VM.

### Step 5: Generate the GPU version of the VM

We derive a second definition from the windowed VM. It uses the same disk:

```bash
virsh -c qemu:///system dumpxml --inactive ornek > pencereli.xml
./makine_uret.py pencereli.xml ayar.conf > gpu.xml
virt-xml-validate gpu.xml domain
virsh -c qemu:///system define gpu.xml
```

**Did it work?** The third command should print `gpu.xml validates`. `virsh -c qemu:///system list --all` should show both `ornek` and `ornek-gpu`.

**If you already have a GPU VM**, do not generate another; the same name cannot be defined twice. Put its name in the `MAKINE` line of `ayar.conf`, put its disks in `DOSYALAR`, and only check that it matches:

```bash
virsh -c qemu:///system dumpxml --inactive ornek-gpu > gpu.xml
./makine_uret.py --denetle gpu.xml ayar.conf
```

It should print `DEFINITION OK`. If not, it lists the differences. A common one: the drafted `EK_AYGITLAR` contains a USB controller that your VM does not have; remove it from the line. If your VM already takes the keyboard and mouse one by one, you can leave `USB_TEKTEK` empty too.

> [!IMPORTANT]
> Do not start `ornek-gpu` before step 6 is finished. Both VMs use the same disk and **must never run at the same time**; once installed, the hook prevents it.

### Step 6: Install

First look at what it would do. Without options it only prints the plan:

```bash
./kur.sh
```

If `CONFLICT` appears above the plan, you still have an older libvirt hook for the same VM. Both would try to move the card at the same time, so the installer stops. Move the old hook **out of** the `/etc/libvirt/hooks` folder and remove your old menu shortcut too. Hooks for other VMs can stay, and so can hooks that only act on `started` and `stopped` (for example to share a folder).

If you are happy with the plan:

```bash
sudo ./kur.sh --apply
sudo /usr/local/lib/tek-gpu/gecis.sh denetle && echo READY
```

Before overwriting any file, the installer copies it to `/var/lib/tek-gpu-kurulum/yedek`.

**Did it work?** The last command should print `READY`. If not, it tells you why (in Turkish; see the error table).

> [!NOTE]
> The installer lets your user start one unit, `tek-gpu.service`, **without a password**. If you do not want that, delete `/etc/polkit-1/rules.d/61-tek-gpu.rules` and you will be asked for a password instead.

### Step 7: The first switch

> [!WARNING]
> A switch closes **every desktop session** on this computer. Unsaved work is lost. Save and close everything first.

1. Open [Black screen recovery](#-black-screen-recovery) on your phone.
2. Click **Switch to VM (with GPU)** in the application menu and confirm.
3. The screen goes dark for a while, then the VM appears.
4. If you get a picture, shut the VM down from its own menu **before 15 minutes have passed**.

Those 15 minutes are a trial limit. If no picture ever appears, the VM is shut down automatically and Linux returns. After the first successful shutdown the limit is removed.

**Did it work?** The Linux login screen should return, and this command should print a `dönüş bitti` ("return finished") line:

```bash
grep 'dönüş bitti' /var/log/tek-gpu.log
```

## 🎮 Everyday use

| You want to | Do this |
|---|---|
| Switch to the VM | **Switch to VM (with GPU)** in the menu |
| Return to Linux | Shut the VM down from its own menu |
| Escape a frozen VM | Press the PC's power button briefly 3 times within 10 seconds |
| Turn the 15-minute limit back on | `sudo /usr/local/lib/tek-gpu/gecis.sh sure ac` |
| See what happened | `less /var/log/tek-gpu.log` |

> [!NOTE]
> On the way back it is **normal** for the screen to go black and the PC to look switched off: it sleeps for a few seconds, it does not reboot. On the tested computer the desktop was back in about 17 seconds from macOS and about 19 seconds from Windows. You get a fresh session; the applications that were open before the switch have been closed. To check whether there was a reboot, run `uptime -s`; it prints when the PC was started.

Do not press any keys while the PC naps on the way back. It is too short for a coffee and just long enough to get curious.

## 🆘 Black screen recovery

Read this **before** your first switch. Follow the steps in order and stop when one works.

1. **Wait.** If the trial limit is active, the VM is shut down after 15 minutes. If it does not comply, it is forced off 90 seconds later.
2. **Press the power button briefly, once.** This asks the VM to shut down. Some systems ignore it or treat it as sleep.
3. **Press the power button briefly 3 times within 10 seconds.** The VM is forced off and the return starts. Unsaved work in the VM is lost.
4. **Wait 6 minutes.** If the return does not finish or the desktop does not start, the watchdog reboots Linux.
5. **If you have SSH access**, connect from another device:

   ```bash
   virsh -c qemu:///system destroy ornek-gpu    # forces the VM off
   tail -n 40 /var/log/tek-gpu.log              # shows what happened
   sudo systemctl reboot                        # if the desktop still does not return
   ```

6. **Last resort:** hold the power button until the PC turns off, then turn it on. This is the same as cutting the power; files being written at that moment may be damaged.

After a reboot, Linux starts normally: the installation starts nothing at boot and the card stays with Linux.

Then look for the cause:

```bash
grep HATA /var/log/tek-gpu.log               # HATA means ERROR
journalctl -b -1 -u tek-gpu-bekci.service    # the previous boot, if there was a reboot
```

If the last line in the log mentions `saniyelik uyku` ("seconds of sleep"), the PC failed to wake up; go back to step 2.

## 🔧 Common errors and fixes

| What you see | Cause | Fix |
|---|---|---|
| `Virtualization is off` or `IOMMU is off` | BIOS setting | Enable SVM and IOMMU (VT-x and VT-d on Intel) |
| `Another device shares the IOMMU group` | The card shares its group | Try another slot or a BIOS update. If that does not help, this setup is not for this PC |
| `modülü çalışan çekirdek için yok` (module missing for the running kernel) | The kernel was updated | Reboot once |
| `Aynı diski kullanan ... açık` (the VM using the same disk is running) | The windowed VM is on | Shut it down first |
| `Başka bir sanal makine ... açık` (another VM is running) | It may be using the card or the memory | Shut it down first |
| `CONFLICT:` | Another hook handles the same VM | See the note in step 6 |
| `Paket güncellemesi sürüyor` (package update in progress) | pacman is running | Wait for it to finish |
| `diski, konuğa verilecek denetleyicide` (disk on a controller to be passed) | A USB drive is mounted | Eject it safely |
| `Boş bellek yetersiz` (not enough free memory) | The VM has too much memory | Lower the VM's memory and `GEREKEN_MB` together |
| `BAR2 küçültülemedi` (could not shrink BAR2) | The card or BIOS does not allow it | Change the Resizable BAR setting in the BIOS and try again |
| Picture but no keyboard | The keyboard is on a USB port that was not passed | Use another port, or fix `ayar.conf` and install again |

After changing `ayar.conf`, run `sudo ./kur.sh --apply` again. If you changed the USB or audio devices, repeat step 5 too.

## 🐛 Known issues

Seen on the tested computer:

- **iMessage and FaceTime sign out.** Sign-in works, then a few seconds later Apple's server rejects the registration with `6001`. The cause is unproven and there is no fix.
- **Motherboard audio sometimes disappears after the return**, leaving only HDMI audio. This repo has no repair script because the fix depends on the audio chip. If you have your own script, put it in the `DONUS_KOMUTU` line; otherwise try a reboot.
- **macOS sometimes offers at most 120 Hz instead of 180 Hz.** The cause is unproven.
- **The card's HDMI/DisplayPort audio is not passed to the VM.** This is deliberate: passing it made the card vanish on return. Use motherboard audio or a USB headset.
- **The warning dialog keeps mentioning the 15-minute limit**, even after the limit has been removed. Only the text is wrong: the dialog cannot read the state folder, which belongs to root. `sudo /usr/local/lib/tek-gpu/gecis.sh sure` shows the real state (`süre sınırı yok` means no limit).
- **Keep `YAZMAC=hayir` ("no") on anything other than an RX 6600.** This setting reads Navi 23-specific addresses inside the card.

Distribution differences (untested): the scripts expect `libvirtd.service`, `display-manager.service` and systemd. The update check only knows pacman.

## 🍏 Example: macOS

The original setup was used with macOS Sequoia 15. This repo does not explain how to install macOS, and it contains **no** macOS, OpenCore, disk image, serial number or Apple key. For installation see:

- [Dortania OpenCore Install Guide](https://dortania.github.io/OpenCore-Install-Guide/)
- [OpenCorePkg](https://github.com/acidanthera/OpenCorePkg) and [WhateverGreen](https://github.com/acidanthera/WhateverGreen)

Details that worked on the original setup:

- The windowed VM and the GPU VM used **separate OpenCore images**. If yours do too, change the OpenCore disk path in `gpu.xml` by hand.
- The GPU image included WhateverGreen and had `ResizeAppleGpuBars` set to `0`.
- macOS must not go to sleep on its own: turn automatic sleep off in System Settings.
- macOS may treat one short press of the power button as sleep. The reliable way is **Shut Down** in the Apple menu, or three presses in an emergency.

> [!CAUTION]
> Apple's macOS license does **not** permit running macOS on computers that are not Apple-branded. Following this example is your decision and your responsibility.

## 🪟 Example: Windows 11 and a second VM

Each VM is installed under its own name, **side by side**, without touching the other. Once your first VM works, repeat steps 4, 5 and 6 for the second one with a separate settings file:

```bash
./denetle.sh --en --ayar win11 > ayar-windows.conf    # then fill in the empty lines
./kur.sh --name windows                               # shows the plan
sudo ./kur.sh --name windows --apply
sudo /usr/local/lib/tek-gpu-windows/gecis.sh denetle && echo READY
```

A second shortcut ending in `windows` appears in the menu. Everything for this VM is called `tek-gpu-windows`; its log is `/var/log/tek-gpu-windows.log` and its watchdog is `tek-gpu-windows-bekci.service`.

**Did it work?** The last command should print `READY` and the menu should show two shortcuts. Only one VM can run at a time; if you try to start the other, the switch stops before it begins.

Also for Windows 11:

- **TPM:** Windows 11 uses a virtual TPM. Add its folder to the `NVRAM` line so that it is backed up on every switch too: `NVRAM="/path/ornek_VARS.fd /path/tpm2"`. `sudo find /var/lib/libvirt/swtpm -name tpm2` shows the path.
- **Resizable BAR:** It lets the CPU see all of the graphics card's memory at once instead of a small part of it; this can make some games faster.

  **It is not an error if it looks disabled at first.** The setup starts with a small 256 MB window on purpose, so there is one less thing that can go wrong on the first switch. Your BIOS setting does not change, and Linux gets its old size back on the return.

  **Turning on the full size:** First make one trouble-free round trip with the small window. Then, in Linux, with the VM shut down:

  ```bash
  sudo /usr/local/lib/tek-gpu-windows/gecis.sh bar tam      # tam = full
  ```

  The setting is tried on the next switch. If you get a picture, shut Windows down from the Start menu; the full size becomes permanent.

  **If there is no picture:** Press the PC's power button briefly 3 times within 10 seconds. The VM is forced off and Linux comes back. Then go back to the small window:

  ```bash
  sudo /usr/local/lib/tek-gpu-windows/gecis.sh bar kucuk    # kucuk = small
  ```

  After a power button press the script already goes back to the small window by itself; this command makes sure. Do not rely on the 15-minute limit: it is lifted after the first successful switch. To see which setting is selected, run the same command with nothing after `bar` (`kucuk`: small, `dene`: full size will be tried on the next switch, `tam`: full size is permanent).

  **Is it on in Windows?** Go to Device Manager > Display adapters > your graphics card > Properties > Resources. If "Large Memory Range" is in the list, it is on. AMD's software calls it Smart Access Memory; it is on the Performance > Tuning page.

  **What was tested?** On 2026-12-29, with the previous setup, the user saw it enabled inside Windows. On 2026-12-30 the version in this repo made a trouble-free round trip with the full-size window, but nobody looked inside Windows to see whether it was on. In that switch the setting had been carried over from the previous setup; turning it on with the `bar tam` command and then switching is **untested**. It has **never been tested** on other computers.

  If Windows is your first and only VM, write `tek-gpu` instead of `tek-gpu-windows` in the commands.
- **Shutting down:** Choose **Shut down** in the Start menu, not "Restart". Do not start a Windows update while the trial limit is active; when the limit runs out, the VM may be forced off.

## 🧹 Undo

1. Shut the VM down and return to the Linux desktop.
2. Uninstall:

   ```bash
   sudo ./kaldir.sh
   ```

   Installed files are removed. Files that existed before the installation are restored from the backup. For an extra VM: `sudo ./kaldir.sh --name windows`.
3. Remove the GPU VM's definition. Do not leave out `--keep-nvram`; the windowed VM uses that file too:

   ```bash
   virsh -c qemu:///system undefine ornek-gpu --keep-nvram
   ```

**Did it work?** `ls /usr/local/lib/tek-gpu` should say "No such file or directory". Your windowed VM and its disk are still there.

The log and backups are kept for inspection: `/var/log/tek-gpu.log`, `/var/lib/tek-gpu`, `/var/lib/tek-gpu-kurulum`.

## 📂 What does each file do?

| File | Job |
|---|---|
| `denetle.sh` | Checks whether the PC is suitable and drafts `ayar.conf`. Read-only |
| `ayar.conf.ornek` | Example settings with comments |
| `makine_uret.py` | Generates the GPU VM definition from the windowed VM |
| `kur.sh`, `kaldir.sh` | Show the plan, install with backups, and undo |
| `dosyalar/gecis.sh` | The real work: takes the card there and back |
| `dosyalar/bekci.py` | Watches the power button, the trial limit and the return |
| `dosyalar/usb_aktar.py` | Passes devices on a shared USB controller one by one |
| `dosyalar/kart_yazmac.py` | Checks whether the card is clean (Navi 23 only, read-only) |
| `dosyalar/kanca.sh` | The libvirt hook; calls `gecis.sh` on start and stop |
| `dosyalar/son-care.sh`, `kapanis-sonu.sh` | Keep a reboot from hanging if the driver has crashed |
| `dosyalar/tek-gpu*` and `61-tek-gpu.rules` | Menu shortcut, systemd units and permission to start |
| `sinama/` | Tests that run on a fake system; they never touch the real card |

If you change the scripts:

```bash
bash sinama/sina_gecis.sh && python3 sinama/sina_bekci.py && bash sinama/sina_kur.sh
```

## 📜 License and responsibility

The code is shared under the [MIT license](LICENSE). Information taken from others and links: [KAYNAKLAR.md](KAYNAKLAR.md).

There is no warranty. This setup controls the display driver, sessions and sleep; data loss and black screens are possible. **Make a backup before you use it; you are responsible for the results.** This project is not affiliated with Apple, AMD or any other company; trademarks belong to their owners.
