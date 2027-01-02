# ASUS TUF Gaming F15 (FX506HC) — OpenCore Hackintosh EFI

OpenCore EFI and hardware-tracking repository for **ASUS TUF Gaming F15 FX506HC** running **macOS Sequoia 15.8.5 (24H350)**.

---

## Hardware Specifications

| Component | Model / Details | Identifier / Path |
| --- | --- | --- |
| **Laptop / Board** | ASUS TUF Gaming F15 (`FX506HC`, HM570) | BIOS `FX506HC.316` (2025-06-17) |
| **CPU** | Intel Core i5-11400H (6C/12T, Tiger Lake-H) | `Cpuid1Data` spoofed (`MacBookPro16,2`) |
| **iGPU** | Intel UHD Graphics (Tiger Lake-H45, 16 EU) | `8086:9A68` (`\_SB.PC00.GFX0` → `IGPU`) |
| **dGPU** | NVIDIA GeForce RTX 3050 Laptop GPU (4 GB, PCIe x8) | `10DE:25A2` (`\_SB.PC00.PEG1.PEGP`) — **Metal 3 via NullMoth `v3.4.1`** |
| **Display** | 15.6" 1920×1080 Internal eDP (`CMN1521`) | Connected to Intel iGPU |
| **Wi-Fi** | Intel Wi-Fi 6E AX210 160MHz | `8086:2725` (`\_SB.PC00.RP08.PXSX`) |
| **Bluetooth** | Intel Wireless Bluetooth | `8087:0032` (USB) |
| **Ethernet** | Realtek PCIe GbE (`RTL8111`/`RTL8168`) | `10EC:8168` (`\_SB.PC00.RP15.PXSX`) |
| **Audio** | Realtek ALC256 (`AppleALC` `layout-id = 77` + `alc-verbs`) | `10EC:0256` / HDA `8086:43C8` |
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
- [x] **Audio (`ALC256`)** — **Internal speakers (`0x14`), internal Microphone Array (`0x12` DMIC), and 3.5mm headphone jack (`0x21`) all confirmed working** via `AppleALC` (`layout-id = 77` + `alc-verbs`).
- [x] **Bluetooth (`8087:0032`)** — Controller active via `IntelBluetoothFirmware` + `IntelBTPatcher` + `BlueToolFixup`.
- [x] **Battery & Power Status** — Battery percentage, charging state, and cycle info reporting via `SMCBatteryManager`.
- [x] **NVMe Storage** — Both internal NVMe drives detected (`NVMeFix`).
- [x] **Dual-GPU Optimus (`Intel Xe 8086:9A68` + `NVIDIA RTX 3050 10DE:25A2`)** — **Verified working!**
  - **Intel Xe Graphics (`8086:9A68`, `lowPower = true`)** drives the desktop, **1920×1080 @ 144 / 90 / 60 / 48 Hz** internal display, zero-copy tiled scanout, **Metal 3** (`12288 MB` dynamic), GuC SLPC boost clocks (`1050–1450 MHz`), and **VideoToolbox hardware decode/encode (H.264 / HEVC / VP9 / AV1)** via `XeGfx v0.3.2` (`device-id = FFFF0000`, `xegfxboot=1 xegfxdual=1`).
  - **NVIDIA GeForce RTX 3050 Laptop GPU (`10DE:25A2`, 4 GB, `lowPower = false`)** runs beside it as a high-performance **Metal 3** discrete GPU (`NVK GA107-A`) via `NullMoth v3.4.1` (`nvfb=1 nvaccel=1 nvfbheads=4 -nvkmsnosmooth`, `AAPL,iokit-ignore-ndrv = <01000000>`, `AMFIPass 1.4.1`, `csr-active-config = 430A0000`). Both GPUs verified passing Metal 3 compute (`1M×64 FMA`: `9.21 ms` Intel Xe / `7.59 ms` RTX 3050).
  - *(Note: prior `WhateverXe 0.9.0` + `AMFIAnchor` iGPU-only EFI with 60 Hz ↔ 144 Hz eDP fix is preserved in git at commit `4f6652d`.)*
- [x] **Wi-Fi & AirDrop (`Intel AX210`)** — Native macOS Wi-Fi menu bar, WPA3, **AirDrop**, and **automatic cold-boot auto-connect confirmed working** via `ForbiddenItlwm.kext` (`0.8.0-alpha.2`, Sequoia `15.8.5 / 24H350` build) + `BTLEAdvFixup.kext` (`0.9.15`) + `-btleadv` + automatic once-per-boot Wi-Fi kickstart in `Tools/tuf-fnkeys/tuf-fnkeys.m`.
- [x] **Built-in HDMI Port (`DDI B` / `AppleIntelFramebuffer@1`)** — **Verified working** directly on Intel UHD iGPU! Installed 8-bit Force-RGB Display Override (`Tools/display-override/DisplayProductID-1` → `/Library/Displays/Contents/Resources/Overrides/DisplayVendorID-4824/DisplayProductID-1`) to fix YCbCr magenta/cyan chroma inversion and broken `1920×1200@30Hz` TV default.
- [x] **Display Brightness & Volume Hotkeys (`F1–F3`, `F7–F8`)** — Volume (`F1–F3`) and **full 100% internal brightness** (`F7–F8` via `SSDT-PNLF` + `BrightnessKeys` + `WhateverXe` `#325` PWM duty scaling for `0x17700 = 96000`) confirmed working.
- [x] **Internal Panel Live Refresh Rate Switching (`CMN1521` 144 Hz ↔ 60 Hz)** — **Verified working** with fast, error-free full eDP link retraining (`TPS1 → TPS3 → 77 77 81`) via patched `WhateverXe` (`-wex-vbt-panel-fallback` for TGL Combo PHY `TGLHBR` swing/pre-emphasis tables, `-wex-edp-no-tps4` to block illegal DP 1.4 TPS4 on DP 1.2 `0x003=0xC1`, `-wex-edp-refresh-modeset`, `-wex-edp-max-lanes`, `-wex-edp-clock-order`, `-wex-edp-aux-hold`, `-wex-edp-tps-late`, `-wex-edp-late-config`, `-wex-edp-no-assr`); default ColorSync profile set to **sRGB IEC61966-2.1**.
- [x] **Function Keys (`F1–F12`, `Fn+Arrows`)** — **All confirmed working!** Volume (`F1–F3`), Mic Mute HUD (`F4`), Aura RGB (`F5`, `Fn+Left/Right` via WMI `0x00100056`), Display Backlight Off/On (`F6`), Brightness (`F7–F8`), Change Display (`F9`), I2C Trackpad Toggle (`F10` via `_Q22` `TPFG = One` + 400 ms debounce → `0x0428` → `e028=e037`, duplicate `Ctrl+Win+F24` swallowed), Real S0ix Sleep (`F11` via `pmset sleepnow` + HUD), Airplane Mode (`F12`), and Keyboard Backlight (`Fn+Up/Down` via WMI `0x00050021`).
- [x] **USB Port Mapping (`UTBMap.kext`)** — Verified working: hardware-exact `UTBMap.kext` derived from OEM `xh_thdd4` ACPI (`XHCI` 9 ports: `HS01–04`, `HS07`, `HS14`, `SS01–03`; `TXHC` 1 port: `SS01` Type-C+Sw). All 3× USB 3.2 Type-A ports and USB-C/Thunderbolt SuperSpeed data (`TXHC.SS01`) active under the 15-port limit.
- [x] **Webcam** — Built-in `USB2.0 HD UVC WebCam` on `XHCI.HS07` (Internal, `255`) confirmed working out of the box.
- [x] **System Stability (Chrome / GPU Hard Freezes Fixed)** — Eliminated full-system lockups (dead USB/keyboard/display, no panic) by adding `-wex-tgl-hold-render-wake`, `-wex-noccs`, and `-wex-no-video` to patched `WhateverXe` (`322ba89`), keeping full Metal 2 acceleration and 1200–1450 MHz host RPS GPU boost clocks.
- [x] **Apple Account / iServices** — Confirmed signed in and working cleanly after injecting `built-in = <01>` on Ethernet (`RP15.PXSX`) and Wi-Fi (`RP08.PXSX`), aligning `ROM` with the hardware MAC, enabling `AdviseFeatures = True`, and rotating to a clean `MacBookPro16,2` SMBIOS (`19244b5`, `1a535e3`).
- [x] **Sleep / Wake (S0ix Deep Idle)** — **Verified working!** Real Modern Standby (`IOPMDeepIdleSupported = Yes`, `IOPMSystemSleepType = 7`) via `SSDT-DEEPIDLE.aml` + `S0ixStandby.kext` (`v0.13.1`) + `DeepIdleInputWake.kext` (`v1.1.1`) + `XeGfx` DC9 (`-xefbsleep xeintelfbpower=229376`) + S0ix PCIe/device power gating (`-s0ixnogpureset -s0ixd3 -s0ixl12 -s0ixclkpm -s0ixwifipm -s0ixhdapm s0ixhdapg=0 -s0ixlpssd3 -s0ixlanpm -s0ixtpmidle -s0ixpwrbtnwake`). Fans stop completely on lid close (`CC7 = 99%`, `PC3 = 99%`, all NVMe/Wi-Fi/LAN links in L1.2 + HDA/I2C/TPM/driverless PCI in D3), fast wake (< 1 s) with display, brightness, trackpad, audio, Wi-Fi, and both GPUs (`XeGfx` + `NullMoth`) resuming cleanly.
- [x] **RTX 3050 Idle Power Saving (`nvrmgc6=1` GC6 Sleep)** — **Verified working!** Installed `XeGfx v0.3.2` GC6-capable `NVRM`/`NVRMFB` (`instalar.sh mux`) + `nvrmgc6=1` + `/Library/GPUBundles/nvmtl-xe/ml-on-intel` (keeps background Core ML / Vision on Intel Xe). RTX 3050 enters GC6 in `~69 ms`, wakes on demand in `~400 ms` (`Failures = 0`, NVRAM guard `nvrm-gc6-starts = %00`), and survives S0ix Deep Idle sleep/wake cleanly. *(Note: full rail power-cut is safely skipped because ASUS BIOS exposes `IOPCIHotPlug = Yes` on `PEG1`.)*
- [x] **AMFIAnchor (`0.1.2`)** — Loaded and active (`InstallStatus = 1`, `b00t0x` CA trusted).

### Not Working / Unsupported
- [ ] **Native Thunderbolt 4 / USB4 PCIe Tunneling (`TDM0` `8086:9A1F`) & USB-C Video Output** — TBT4 tunneling is unsupported on x86 macOS (`AppleThunderboltNHI` lacks Tiger Lake USB4 SCM support). USB-C/Thunderbolt SuperSpeed **data** (`TXHC` `8086:9A17`) works cleanly; USB-C video output is left out of scope in favor of the built-in HDMI port.

---

## Next Up / Optional Polish

- Everything on the hardware checklist (aside from unsupported Tiger Lake Thunderbolt 4 tunneling) is now verified working and finalized!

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
| `14d6e68` | Add `-wex-tgl-throttle-guard` (NULL streamer CR2 `0x70` fix) and `-wex-tgl-edp-force` (FX506 GOP eDP handoff, `#238`) to `WhateverXe` `0.9.0` |
| `0818c38` | Mark Intel UHD `0x9A68` Metal 2 acceleration (1536 MB @ 144 Hz) and RTX 3050 disable verified in `README.md` |
| `25212ea` | Confirm AirDrop working on Intel AX210 (`ForbiddenItlwm 0.8.0-alpha.2`) in `README.md` |
| `73cea48` | Add `SSDT-FNKEYS.aml` + `VoodooPS2Keyboard` profile + `Tools/tuf-fnkeys` LaunchAgent for `F4–F6`, `F9–F12`, Aura RGB (`0x00100056`), and keyboard backlight (`0x00050021`) |
| `6141832` | Document `/var/db/.com.apple.iokit.graphics` reset for 60 Hz black-screen recovery in `README.md` |
| `21200a4` | Inject 144 Hz-only `CMN1521` EDID via `AAPL00,override-no-connect` in `OC/config.plist` |
| `d12b2b3` | Fix `F6`/`F11` wake (DisplayServices backlight toggle + safe Lock Screen), add native macOS glass HUD for `F4`/`F6`/`F9`/`F12`, add `Ctrl+Win+F24` macro for `F10` trackpad toggle, and add `/Library/Displays` 144 Hz-only override plist |
| `8fd4f9f` | Update `README.md` with `#325` PWM full-brightness fix |
| `a97765f` | Switch `AppleALC` `ALC256` `layout-id` from `66` to `77` to enable Pin `0x12` built-in Microphone Array on FX506HC |
| `ef820db` | Mark full brightness, internal microphone, and 144 Hz-only Display Override verified; document Tiger Lake `8086:9A1F` Thunderbolt 4 limitation in `README.md` |
| `e2b642e` | Replace `UTBDefault.kext` with hardware-exact `UTBMap.kext` (from OEM `xh_thdd4` ACPI: `XHCI` 9 ports incl. `SS01–SS03`, `TXHC` `SS01` Type-C+Sw) to restore USB 3.0+ ports |
| `4ae8e5e` | Mark `UTBMap.kext` (USB 3.2 Type-A + USB-C SuperSpeed data) verified and move external HDMI/USB-C display to Not Working in `README.md` |
| `cac07af` | Add 8-bit Force-RGB Display Override (`Tools/display-override/DisplayProductID-1`) for built-in Intel iGPU HDMI (`DDI B` / `KK TV`) to fix YCbCr magenta/cyan chroma inversion and broken `1920×1200@30Hz` default |
| `fd9dda4` | Mark built-in HDMI (`KK TV (RGB)`) verified working and add automatic once-per-boot Wi-Fi kickstart in `Tools/tuf-fnkeys/tuf-fnkeys.m` for `ForbiddenItlwm`'s `SCAN_MANAGER_STATE_HALTED` boot race |
| `9c58d9b` | Switch `AppleALC` `ALC256` `layout-id` to `100` (adds COEF verbs `0x10=0x0020` & `0x45=0x5089` for 3.5mm headphone combo jack while keeping `0x14` speakers + `0x12` internal mic) and add `TXHC.HS01` to `UTBMap.kext` for USB-C USB 2.0 audio dongles |
| `179d3a2` | Mark Wi-Fi cold-boot auto-connect verified; restore `layout-id = 77` and enable `alc-verbs = <01000000>` for live `ALC256` headphone amp COEF initialization |
| `8fbb52f` | Mark 3.5mm headphone jack verified working on `ALC256` `layout-id = 77` |
| `6d42991` | Skip `GPU_TICKS` (`0x2910`) in `WhateverXe`'s GPU hang dump |
| `3642755` | Fix `SSDT-Disable_GPU_PEG1.aml` (`ECOK` guard around `PGOF`) so RTX 3050 power-off runs at boot |
| `e2c5671` | Document first boot with the RTX 3050 power-off fix |
| `322ba89` | Prevent TGL-H Chrome/GPU hard freezes with `-wex-tgl-hold-render-wake`, `-wex-noccs`, and `-wex-no-video` in `WhateverXe` and `OC/config.plist` |
| `25a237b` | Mark Chrome/GPU freeze fix, `F4` mic mute, and webcam verified in `README.md` |
| `19244b5` | Mark Ethernet (`RP15`) and Wi-Fi (`RP08`) `built-in = <01>` and align `ROM` with `en0` MAC for iServices |
| `1a535e3` | Rotate `MacBookPro16,2` SMBIOS (`Serial`/`MLB`/`UUID`) via Acidanthera `macserial` and enable `AdviseFeatures = True` |
| `7c83a27` | Mark Apple Account / iServices verified working in `README.md` |
| `4f6652d` | Fix 60 Hz ↔ 144 Hz internal eDP link training & live refresh switching (`-wex-vbt-panel-fallback`, `-wex-edp-no-tps4`, `-wex-edp-refresh-modeset`, i915 TGL-H eDP training sequence) in `WhateverXe` and `OC/config.plist`; remove 144 Hz-only EDID lock |
| `648ce00` | Switch main EFI to verified Dual-GPU Optimus (`XeGfx v0.3.2` Intel Xe Metal 3 + `NullMoth v3.4.1` NVIDIA RTX 3050 Metal 3, `AMFIPass 1.4.1`, `xegfxdual=1`) |
| `fee58f4` | Enable verified S0ix Deep Idle sleep/wake (`SSDT-DEEPIDLE.aml`, `S0ixStandby v0.13.1`, `DeepIdleInputWake v1.1.1`, `-xefbsleep`, `xeintelfbpower=229376` DC9, PCIe L1.2 & device D3 power-gating) |
| `e8c8a10` | Enable verified RTX 3050 idle GC6 power saving (`nvrmgc6=1`) alongside S0ix Deep Idle sleep/wake |
| `b5a8509` | Fix `Fn+F10` I2C trackpad toggle (`_Q22` `TPFG = One` + 400 ms debounce → `0x0428`, swallow duplicate `Ctrl+Win+F24` macro) and switch `Fn+F11` to real S0ix Sleep (`pmset sleepnow`) |
| *(latest)* | Remove `-v` verbose boot, add `xeintelfbblmin=0` for full pitch-black `Fn+F6` backlight off, and add 5 s spam guard to `Fn+F11` sleep in `Tools/tuf-fnkeys` |
