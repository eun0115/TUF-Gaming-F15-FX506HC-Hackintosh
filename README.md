# ASUS TUF Gaming F15 (FX506HC) — OpenCore Hackintosh EFI

OpenCore EFI and hardware-tracking repository for **ASUS TUF Gaming F15 FX506HC** running **macOS Sequoia 15.8.5 (24H350)**.

---

## Hardware Specifications

| Component | Model / Details | Identifier / Path |
| --- | --- | --- |
| **Laptop / Board** | ASUS TUF Gaming F15 (`FX506HC`, HM570) | BIOS `FX506HC.316` (2025-06-17) |
| **CPU** | Intel Core i5-11400H (6C/12T, Tiger Lake-H) | `Cpuid1Data` spoofed (`MacBookPro16,2`) |
| **iGPU** | Intel UHD Graphics (Tiger Lake-H45, 16 EU) | `8086:9A68` (`\_SB.PC00.GFX0` → `IGPU`) |
| **dGPU** | NVIDIA GeForce RTX 3050 Laptop GPU | `10DE:25A2` (`\_SB.PC00.PEG1.PEGP`) — *Unsupported in macOS* |
| **Display** | 15.6" 1920×1080 Internal eDP (`CMN1521`) | Connected to Intel iGPU |
| **Wi-Fi** | Intel Wi-Fi 6E AX210 160MHz | `8086:2725` (`\_SB.PC00.RP08.PXSX`) |
| **Bluetooth** | Intel Wireless Bluetooth | `8087:0032` (USB) |
| **Ethernet** | Realtek PCIe GbE (`RTL8111`/`RTL8168`) | `10EC:8168` (`\_SB.PC00.RP15.PXSX`) |
| **Audio** | Realtek ALC256 (`AppleALC` `layout-id = 66`) | `10EC:0256` / HDA `8086:43C8` |
| **Trackpad** | ASUS Precision Touchpad (`ELAN1203`, I2C HID) | `\_SB.PC00.I2C0.TPD0` (`8086:43E8`, `INT34C6`) |
| **Keyboard** | Standard PS/2 Keyboard | `MSFT0001` (`\_SB.PC00.LPCB.PS2K`) |
| **Storage** | Samsung PM951 256 GB NVMe (macOS) + Intel 670p 512 GB NVMe | `RP17.PXSX` / `PEG0.PEGP` |
| **SMBIOS** | `MacBookPro16,2` | — |

---

## Status Checklist

### Working
- [x] **Boot & OpenCore** — Boots macOS Sequoia 15.8.5 cleanly from internal SSD (`disk1s1`).
- [x] **Trackpad (`ELAN1203`)** — Fixed via `SSDT-TPD0.aml` + `I2C0.TPD0._STA → XSTA` rename + `VoodooI2C` 2.9.1 / `VoodooI2CHID` / `VoodooInput` (full Precision multitouch, polling mode).
- [x] **Internal Keyboard (`MSFT0001`)** — Working via `VoodooPS2Controller` + `VoodooPS2Keyboard`.
- [x] **Ethernet (`RTL8111`)** — Working on `en0` via `RealtekRTL8111.kext`.
- [x] **Audio (`ALC256`)** — Internal speakers, line input, and internal microphone detected via `AppleALC` (`layout-id = 66`).
- [x] **Bluetooth (`8087:0032`)** — Controller active via `IntelBluetoothFirmware` + `IntelBTPatcher` + `BlueToolFixup`.
- [x] **Battery & Power Status** — Battery percentage, charging state, and cycle info reporting via `SMCBatteryManager`.
- [x] **NVMe Storage** — Both internal NVMe drives detected (`NVMeFix`).
- [x] **AMFIAnchor (`0.1.2`)** — Loaded and active (`InstallStatus = 1`, `b00t0x` CA trusted).

### In Progress / Needs Verification
- [ ] **Wi-Fi & AirDrop (`Intel AX210`)** — Switched to `ForbiddenItlwm.kext` (`0.8.0-alpha.2`, Sequoia `15.8.5 / 24H350` build) + `BTLEAdvFixup.kext` (`0.9.15`, replacing `IntelBTPatcher`) + `-btleadv` for native macOS Wi-Fi menu bar, WPA3, AirDrop, Handoff, and Universal Clipboard with zero root patches. Needs sync to internal ESP & reboot test.
- [ ] **Graphics Acceleration (`Intel UHD 8086:9A68`)** — `WhateverXe` 0.9.0, `AMFIAnchor` 0.1.2, and `WhateverXe-Graphics` 0.4.6 (`AppleIntelTGLCompat`, `AppleIntelTGLGraphics`, `AppleIntelTGLGraphicsFramebuffer`) all load in the kernel, **but `IGPU@2` is still falling back to `.Display_boot` (`IONDRVFramebuffer`, 7 MB VRAM)**. Next step: inspect `WhateverXe` / `AppleIntelTGLGraphicsFramebuffer` logs to get full Metal/QE/CI acceleration on `0x9A68`.
- [ ] **Display Brightness & Hotkeys** — Needs testing once Intel Xe framebuffer attaches (`SSDT-PNLF` + `BrightnessKeys`).
- [ ] **External Display (HDMI / USB-C DP)** — Untested (note: HDMI may be wired to the NVIDIA dGPU; USB-C/Thunderbolt DP wiring to be verified).
- [ ] **USB Port Mapping** — Currently using generic `USBToolBox` + `UTBDefault`; custom per-port `UTBMap.kext` still to be generated.
- [ ] **Sleep / Wake** — Untested (wait until graphics acceleration and dGPU disable are finalized).
- [ ] **Webcam & Internal Mic Recording** — Webcam enumerated over USB; real-world mic/camera test pending.

### Not Working / Needs Fix
- [ ] **NVIDIA RTX 3050 dGPU Disable** — `10DE:25A2` still appears in `SPDisplaysDataType` (`PEG1@1/PEGP@0`); `SSDT-Disable_GPU_PEG1.aml` needs investigation so the dGPU powers down cleanly for battery life and thermals.
- [ ] **NVIDIA RTX 3050 Acceleration** — Permanently unsupported in macOS (no Ampere drivers).

---

## Priority Fix Queue

1. **Graphics Acceleration (`8086:9A68`)** — Diagnose why `AppleIntelTGLGraphicsFramebuffer` falls back to `IONDRVFramebuffer` (7 MB) despite all `WhateverXe-Graphics` kexts loading.
2. **Wi-Fi & AirDrop Verification (`Intel AX210`)** — Boot with `ForbiddenItlwm 0.8.0-alpha.2` + `BTLEAdvFixup 0.9.15`, confirm native Wi-Fi menu bar and AirDrop.
3. **Disable RTX 3050 dGPU** — Fix ACPI `_OFF` path for `\_SB.PC00.PEG1.PEGP` to eliminate idle power draw.
4. **Custom USB Mapping & Sleep/Wake** — Replace `UTBDefault.kext` with a proper `UTBMap.kext` and verify sleep/wake.

---

## Commit Tracking

| Commit | Change |
| --- | --- |
| `d5a14cd` | Initial baseline EFI snapshot |
| `9bb3b0d` | Add `AMFIAnchor` 0.1.2 + `AMFIAnchorInjector` and set `csr-active-config = 03080000` for `WhateverXe` 0.9.0 |
| `c797eb5` | Switch Intel AX210 from OCLP-dependent `AirportItlwm` stack to rootless `itlwm.kext` (`v2.3.0-51543d6`) |
| `b881bba` | Add `SSDT-TPD0.aml` + surgical `DSDT` rename to expose `ELAN1203` (`I2C0.TPD0`) and disable `VoodooPS2Mouse`/`VoodooPS2Trackpad` |
| `e026418` | Add `README.md` with hardware specs, status checklist, and fix tracker |
| *(latest)* | Switch Intel AX210 to native `ForbiddenItlwm` `0.8.0-alpha.2` + `BTLEAdvFixup` `0.9.15` (Sequoia `15.8.5 / 24H350`) and add `-btleadv` |
