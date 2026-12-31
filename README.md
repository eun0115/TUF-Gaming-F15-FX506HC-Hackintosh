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
- [x] **Wi-Fi & AirDrop (`Intel AX210`)** — Working natively via `ForbiddenItlwm.kext` (`0.8.0-alpha.2`, Sequoia `15.8.5 / 24H350` build) + `BTLEAdvFixup.kext` (`0.9.15`, replacing `IntelBTPatcher`) + `-btleadv` (`ItlwmAWDLBuildCheck = verified`, `BTLEAdvHookRouted = 1`, `ITLAWDLCoexChannel = 149`, zero root patches).
- [x] **AMFIAnchor (`0.1.2`)** — Loaded and active (`InstallStatus = 1`, `b00t0x` CA trusted).

### In Progress / Needs Verification
- [ ] **Graphics Acceleration (`Intel UHD 8086:9A68`)** — Patched `WhateverXe 0.9.0` with all three Tiger Lake-H45 / ASUS FX506 fixes: (1) VCS2-only GT1 admission (`0x9140 = 0x000E00FB`, `#317`) + `mobilePrimaryVCS2` routing, (2) Elezorn's `-wex-skip-gputicks` (`0x2910` MCE fix, `#11`), and (3) `HO4RLZ-SUDI`'s `-wex-tgl-throttle-guard` (NULL streamer CR2 `0x70` panic fix) + `-wex-tgl-edp-force` (0.5% GOP clock slack + force-keep GOP eDP link on FX506 144 Hz panel, `#238`); ready for reboot verification.
- [ ] **NVIDIA RTX 3050 dGPU Disable (`10DE:25A2`)** — Updated `SSDT-Disable_GPU_PEG1.aml` to call `\_SB.PC00.PEG1.PG00._OFF ()` from `PEGP._INI` and added `DeviceProperties` (`class-code = FFFFFFFF`, `disable-gpu = 01000000`, `IOName = #display`/`#audio`) to hide both the RTX 3050 and its HDMI Audio (`10DE:2291`); ready for reboot verification.
- [ ] **Display Brightness & Hotkeys** — Needs testing once Intel Xe framebuffer attaches (`SSDT-PNLF` + `BrightnessKeys`).
- [ ] **External Display (HDMI / USB-C DP)** — Untested (note: HDMI may be wired to the NVIDIA dGPU; USB-C/Thunderbolt DP wiring to be verified).
- [ ] **USB Port Mapping** — Currently using generic `USBToolBox` + `UTBDefault`; custom per-port `UTBMap.kext` still to be generated.
- [ ] **Sleep / Wake** — Untested (wait until graphics acceleration and dGPU disable are finalized).
- [ ] **Webcam & Internal Mic Recording** — Webcam enumerated over USB; real-world mic/camera test pending.

### Not Working / Unsupported
- [ ] **NVIDIA RTX 3050 Acceleration** — Permanently unsupported in macOS (no Ampere drivers); disabled via ACPI + `DeviceProperties`.

---

## Priority Fix Queue

1. **Verify Graphics Acceleration (`8086:9A68`)** — Reboot with patched `WhateverXe.kext` (VCS2-only TGL GT1 fix) and confirm `XELPSmallGTQualified = Yes` + Metal acceleration (add `-wex-tgl-edp-keep` if internal eDP goes dark).
2. **Verify RTX 3050 Disable** — Confirm `10DE:25A2` no longer appears in `SPDisplaysDataType` after reboot.
3. **Custom USB Mapping & Sleep/Wake** — Replace `UTBDefault.kext` with a proper `UTBMap.kext` and verify sleep/wake.
4. **Display Brightness & Audio/Mic Real-World Test** — Verify backlight control and microphone recording once Intel Xe framebuffer attaches.

---

## Commit Tracking

| Commit | Change |
| --- | --- |
| `d5a14cd` | Initial baseline EFI snapshot |
| `9bb3b0d` | Add `AMFIAnchor` 0.1.2 + `AMFIAnchorInjector` and set `csr-active-config = 03080000` for `WhateverXe` 0.9.0 |
| `c797eb5` | Switch Intel AX210 from OCLP-dependent `AirportItlwm` stack to rootless `itlwm.kext` (`v2.3.0-51543d6`) |
| `b881bba` | Add `SSDT-TPD0.aml` + surgical `DSDT` rename to expose `ELAN1203` (`I2C0.TPD0`) and disable `VoodooPS2Mouse`/`VoodooPS2Trackpad` |
| `e026418` | Add `README.md` with hardware specs, status checklist, and fix tracker |
| `2ecceef` | Switch Intel AX210 to native `ForbiddenItlwm` `0.8.0-alpha.2` + `BTLEAdvFixup` `0.9.15` (Sequoia `15.8.5 / 24H350`) and add `-btleadv` |
| `6145aa2` | Power off RTX 3050 via `PG00._OFF` in `SSDT-Disable_GPU_PEG1.aml` and hide PEG1 dGPU + HDAU via `DeviceProperties` |
| `6253637` | Patch `WhateverXe` `0.9.0` to admit VCS2-only TGL-H GT1 (`8086:9A68`, fuse `0x9140 = 0x000E00FB`) and route via `mobilePrimaryVCS2` |
| `906609f` | Add Elezorn's `-wex-skip-gputicks` (`GPU_TICKS 0x2910` MCE fix, `#11`) to `WhateverXe` `0.9.0` and enable `-wex-skip-gputicks -wex-tgl-edp-keep` |
| *(latest)* | Add `-wex-tgl-throttle-guard` (NULL streamer CR2 `0x70` fix) and `-wex-tgl-edp-force` (FX506 GOP eDP handoff, `#238`) to `WhateverXe` `0.9.0` |
