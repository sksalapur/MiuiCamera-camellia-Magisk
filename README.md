# MIUI 14 Camera for `camellia` / `camellian` (Magisk / KernelSU / APatch)

Unified single-branch root module packaging stock **MIUI 14 Camera** (`V14.0.6.0.TKSINXM`, `4.5.003000.2`) with install-time and boot-time compatibility fixes for the **`camellia` family** (**Redmi Note 10 5G / Redmi Note 10T 5G / POCO M3 Pro 5G** — `camellia` / `camellian` / `camelliain` / `camelliagl` / `camelliacn` / `camelliap` / `camellianp`).

**Release:** [v2.0](https://github.com/sksalapur/MiuiCamera-camellia-Magisk/releases/tag/v2.0) · **Support:** [Telegram (`@camellia_builds_by_sks`)](https://t.me/camellia_builds_by_sks)

[![Telegram Support](https://img.shields.io/badge/Telegram_Support-Camellia_Lab-26A5E4?style=for-the-badge&logo=telegram&logoColor=white)](https://t.me/camellia_builds_by_sks)

> [!WARNING]
> **Testing Status (`v2.0`):** Tested live on **`M2103K19I` (`camellia`, India)** on these **four exact ROMs** only:
> - **LineageOS `24.0-20261225-UNOFFICIAL`** (Android `17`) by **[cristidclxvi](https://github.com/cristidclxvi)** — Magisk `31.1`
> - **LineageOS `21.0-20240614-UNOFFICIAL`** (Android `14`) by **`nisel11`** — Magisk `31.1`
> - **ArrowOS `13.1ext-vanilla-20261219`** (Android `13`) by **`Orbit83`** — Magisk `31.1`
> - **ColorOSPro-ID ext1 (`20261213`, Android `17`, `PMB110` / `OP64D7L1` port)** by **`Orbit83`** — BakaSU `4.2.0-rc3` + `Hybrid-Mount` `v6.3.0`
>
> **Untested on other custom ROMs, other ports, Android `15–16`, APatch, and other hardware variants** (`M2103K19C`, `M2103K19G`, `M2103K19PI`, `M2103K19PG`). Testers are welcome — report results (with `logcat -b all` + `dmesg` if anything breaks) in [Telegram (`@camellia_builds_by_sks`)](https://t.me/camellia_builds_by_sks) or GitHub Issues.

> [!CAUTION]
> **Port ROM Warning (`ColorOSPro-ID ext1` ONLY):** Port compatibility in `v2.0` was built and tested **exclusively** for **ColorOSPro-ID ext1 (`20261213`, Android `17`, `PMB110` / `OP64D7L1`) by `Orbit83`**. **Flashing on other port ROMs is untested and will likely fail** if their `/vendor` camera HAL, props, or SELinux labels differ. On **ColorOSPro-ID ext1**, this module **replaces the bundled Leica Camera (`6.0.001240.1`)** in `/system_ext/priv-app/MiuiCamera` with stock `camellia` MIUI 14 Camera (`4.5.003000.2`).

> [!IMPORTANT]
> **There is no standalone "48 MP driver" in this module.** The actual 48 MP sensor/ISP driver and HAL live in your ROM's `/vendor` partition (`530+` vendor files) and kernel. This module supplies only the `system_ext` MIUI Camera app, 5 Xiaomi JNI/ISP helper libraries, permissions, `device_features` XMLs, properties, SELinux rules, and flash-time patchers. Your ROM must already ship a MIUI 14-compatible MediaTek `camellia` `/vendor` camera HAL (`vendor.mediatek.hardware.camera.isphal@1.0`).

> [!WARNING]
> **Do NOT flash on VoltageOS 6.4+ or Project Infinity X 4.3+ by `@sksalapur`** — stock MIUI 14 Camera is already built in natively.

> [!IMPORTANT]
> **KernelSU / BakaSU / APatch users:** Modern versions require a **mount metamodule** (e.g., **[Hybrid Mount](https://github.com/Hybrid-Mount/meta-hybrid_mount)** or **[meta-overlayfs](https://github.com/KernelSU-Modules-Repo/meta-overlayfs)**) installed and rebooted **before** flashing this module — otherwise `/system_ext` and `/product` will not mount and the Camera app will not appear or replace cleanly. Magisk mounts natively and does not need a metamodule.

---

## Tested ROMs & Results

All live hardware tests below were run on **`M2103K19I` (`camellia`, India)**, SELinux **`Enforcing`**:

| ROM (Maintainer) | Android | Root Setup | Status & Key Findings |
| --- | --- | --- | --- |
| **LineageOS `24.0-20261225`** (`cristidclxvi`) | `17` (SDK `37`) | Magisk `31.1` | **PASS** — 12 MP, 48 MP (`6000×8000`, `8.53 MB`), Portrait rear/front, `10×` zoom (`sensesr.bypass=1`), 1080p30 video, slow-mo `HSR_120` (`118.63 fps`, `0/1,215` dup frames), `RefBase` mode-switch delay fixed (`23,710 → 2`), `Aperture` preserved |
| **LineageOS `21.0-20240614`** (`nisel11`) | `14` (SDK `34`) | Magisk `31.1` | **PASS** — Fixed `94.29%` green 48 MP bug via `cameraserver vendor_camera_prop` (`6000×8000`, `7.43–7.71 MB`, `0.19–0.26%` green); 12 MP clean (`4.93 MB`, `0.33%` green) |
| **ArrowOS `13.1ext-vanilla-20261219`** (`Orbit83`) | `13` (SDK `33`) | Magisk `31.1` | **PASS** — Fixed startup crash (`libsdk_sr.so` mislabeled `vendor_file`), added `platform_app` rules, prevented 48 MP green bug (`6000×8000`, `7.08 MB`, `0.04%` green; 12 MP `4.46 MB`, `0.00%` green); zero AVCs/crashes; `Aperture` preserved |
| **ColorOSPro-ID ext1 `20261213`** (`Orbit83`, **`PMB110` / `OP64D7L1` port**) | `17` (SDK `37`) | BakaSU `4.2.0-rc3` + `Hybrid-Mount` `v6.3.0` *(default `overlay`, `disable_umount=false`, `kernel_umount=1`)* | **PASS (this port ONLY)** — Works out of the box with zero manual toggles; replaces bundled **Leica Camera `6.0.001240.1`** with stock `4.5.003000.2`; fixes `/vendor/build.prop` detection, `Build.DEVICE` (`OP64D7L1 → camellia`), `4.19` SUSFS `mnt_id >= 2e9` mount skip, stale `package_cache` + icon cache, and `vendor_default_prop` `sensesr.bypass=1` fallback; 48 MP (`6000×8000`, `6.97–7.21 MB`, `0.04–0.19%` green), `10×` zoom & 12 MP clean |
| **Other custom ROMs / other ports / A15–16 / APatch / other variants** | — | — | **Untested** — testers welcome |

---

## What Changed in `v2.0`

- **Single unified branch & zip:** Merged `port-roms` (`v1.0.1-port`) into `main` — no more separate zips for regular ROMs vs. port/spoofed setups.
- **LineageOS `21.0` & ArrowOS `13.1` `48 MP` green-output fix:** Added `allow cameraserver vendor_camera_prop file { read open getattr map }` in `sepolicy.rule` so `SessionConfigurationUtils::roundBufferDimensionNearest()` reads `persist.vendor.camera.privapp.list` and stops clamping `8000×6000` to `1920×1440`.
- **Android `13–15` `platform_app` SELinux rules:** Added a dedicated `platform_app` domain block alongside `priv_app`, `platform_app_36`, and `priv_app_36` (zero duplicate or overlapping rules).
- **Conditional `libsdk_sr.so` `vendor_file` fallback (`customize.sh`):** Appends `platform_app`/`priv_app vendor_file` rules **only** when `/vendor/lib64/libsdk_sr.so` is missing from `vendor_file_contexts` (e.g., ArrowOS `13.1`), fixing `open libmialgoengine.so failed! -> library "libsdk_sr.so" not found` without broadening permissions on properly labeled ROMs.
- **Conditional `vendor_default_prop` read fallback (`customize.sh`):** Appends read-only `vendor_default_prop` rules **only** when `vendor.camera.sensesr.bypass` is missing from `vendor_property_contexts` (e.g., ColorOSPro-ID ext1), so `libsdk_sr.so` reads `bypass=1` instead of crashing with uncaught `8BclError` at `10×` zoom.
- **Multi-prop + `/vendor/build.prop` device detection (`customize.sh`):** Checks `ro.product.vendor.device`, `ro.product.odm.device`, `ro.product.bootimage.device`, `ro.product.device`, `ro.build.product`, then falls back to `/vendor/build.prop` when port ROMs (like ColorOSPro-ID ext1 `OP64D7L1`/`PMB110`) override runtime props.
- **Pre-existing `MiuiCamera` replacement notice & cleanup (`customize.sh` & `uninstall.sh`):** Displays a highlighted notice whenever an existing `MiuiCamera` package is detected (in `/system_ext`, `/product`, `/system`, or via `pm path com.android.camera`), sets `REPLACE` for all detected `MiuiCamera` paths, and clears `/data/system/package_cache/*/*MiuiCamera*` on install and uninstall so replacing a bundled camera (like ColorOSPro-ID ext1's Leica Camera) re-parses cleanly without extra reboots.
- **Pre-zygote `Build.DEVICE` fix (`post-fs-data.sh`):** When `ro.product.device` is overridden (e.g., `OP64D7L1` or spoofed devices), resets it to `camellia` before `zygote64` starts so `MiuiCamera` resolves `com.mi.device.Camellia` instead of closing after 3 seconds with *"incompatible with your device model"*.
- **Automatic `4.19` SUSFS low-`mnt_id` remount + icon cache refresh (`service.sh`):** On `4.19` SUSFS kernels (e.g., `XCODEv3` on ColorOSPro-ID ext1) that stamp early-boot mounts with `mnt_id >= 2000000000` and silently skip them for app UIDs `>= 10000`, waits until the kernel assigns normal `mnt_id < 2000000000`, peels high-`mnt_id` mounts inside `zygote64` (including `Hybrid-Mount`'s `tmpfs` directory), re-mounts cleanly, and refreshes ColorOS Launcher's stale `app_icons.db` so the bundled MIUI 14 Camera icon loads automatically. Zero-cost no-op on Magisk and non-SUSFS kernels.
- **Missing metamodule warning (`customize.sh`):** Displays a highlighted warning banner to KernelSU / BakaSU / APatch users when `/data/adb/metamodule` is absent, calling out `Hybrid Mount` and `meta-overlayfs` (never aborts and never auto-bundles a metamodule).

---

## Existing Core Components (from `v1.0`)

1. **Dynamic `libgui.so` `Surface::connect` vtable patcher (`src/patch_vtable.c` → `bin/patch_vtable`):** Supports native Android 13 offsets (`+0x158` / `+0x150`) and dynamic Android 14–17+ resolution (e.g., `+0xb8` on Android 17) across `libcamera_algoup_jni.xiaomi.so`, `libcamera_mianode_jni.xiaomi.so`, and `libcamera_ispinterface_jni.xiaomi.so`.
2. **Conditional `userdebug` `RefBase` stall bypass (`src/patch_refbase.c` → `bin/patch_refbase`):** Patches a copy of `/vendor/lib64/libutils.so` only when `CallStack::logStackInternal` is present, eliminating `4.5–7.5 s` mode-switch stalls on `userdebug` ROMs like LineageOS `24.0`.
3. **APK-side `StreamConfigurationMap` compatibility (`CameraConstructCompat.smali`):** Dynamically dispatches `15`/`18`/`21`/`22`-arg constructors — no ROM-side `frameworks/base` patch required.
4. **Permissions & props:** Ships `android.permission.SYSTEM_CAMERA`, `vendor.camera.sensesr.bypass=1`, `support_super_resolution=false`, and safe merging of `com.android.camera` into `persist.vendor.camera.privapp.list`.

---

## Requirements

- **Device:** `camellia` / `camellian` / `camelliain` / `camelliagl` / `camelliacn` / `camelliap` / `camellianp` (`arm64`)
- **Root:** Magisk (tested on `31.1`), KernelSU / BakaSU (tested on `4.2.0-rc3` with `Hybrid-Mount` `v6.3.0`), or APatch (untested)
- **Mount metamodule (KernelSU / BakaSU / APatch only):** Install `Hybrid Mount` or `meta-overlayfs` and reboot **before** flashing this module
- **Host ROM:** Ships a MIUI 14-compatible MT6833 `/vendor` camera HAL (`camerahalserver`, `vendor.mediatek.hardware.camera.isphal@1.0`) and `/system/lib64/libxml2.so`

## Installation & Uninstall

1. Download `MiuiCamera-camellia-Magisk-KSU-v2.0.zip` (and `SHA256SUMS.txt`) from [Releases](https://github.com/sksalapur/MiuiCamera-camellia-Magisk/releases/tag/v2.0).
2. *(KernelSU / BakaSU / APatch only)* Ensure a mount metamodule (`Hybrid Mount` or `meta-overlayfs`) is already installed (default `Hybrid Mount` `overlay` mode and default `BakaSU` `kernel_umount=1` work out of the box).
3. Flash the zip in your root manager and **reboot**.
4. **Upgrading from `v1.0` / `v1.0.1-port`:** Flash `v2.0` directly over it and reboot.
5. **Uninstall:** Remove the module in your root manager and reboot (`uninstall.sh` cleans `persist.vendor.camera.privapp.list` and `/data/system/package_cache/*/*MiuiCamera*`).

> [!TIP]
> - **Magisk `"Unable to find preinit dir"`:** If you flash right after first boot and see that line before `Done`, wait ~1 minute after boot, then toggle the module off/on (or re-flash) so `sepolicy.rule` is written into Magisk's preinit partition.
> - **ColorOSPro-ID ext1 launcher icon & boot delay:** The official MIUI 14 Camera icon (`ic_launcher_camera`) is already bundled inside `MiuiCamera.apk`. On ColorOSPro-ID ext1 (`4.19` SUSFS), `service.sh` waits **~1.5 min after boot** until the kernel stops assigning `mnt_id >= 2000000000`, re-mounts inside `zygote64`, and automatically refreshes ColorOS Launcher's `app_icons.db` so the icon and `"Camera"` label load on pure default `BakaSU` / `Hybrid Mount` settings (no manual toggles needed). If it ever looks stale after a manual toggle, clear Launcher storage/cache or remove `app_icons.db` and restart Launcher.
> - **Harmless log noise:** On `4.14` ROMs (`LineageOS 24.0`), `dmabuf:` `{ getattr }` and `qemu_hw_prop` `{ read }` AVC lines do not affect captures. On `ColorOSPro-ID ext1` (no `/vendor/lib64/libutils.so`), a brief `RefBase` burst may occur on cold init before mode switches settle under `1 s`.

---

## Repository Contents

This public repository tracks **only** open-source patcher code (`src/`), module scripts, SELinux rules, XML/text configs, and documentation. Proprietary Xiaomi binaries (`MiuiCamera.apk` and `system/system_ext/lib64/*.so`), compiled helper binaries (`bin/`), release archives (`*.zip`), and `SHA256SUMS*.txt` are excluded via `.gitignore`. Download the ready-to-flash zip from **GitHub Releases**.

---

## Credits & Acknowledgments

- **Xiaomi / MediaTek (`V14.0.6.0.TKSINXM`)** — Stock MIUI 14 Camera APK, Xiaomi JNI/ISP libraries, and `device_features` configs.
- **[cristidclxvi](https://github.com/cristidclxvi)** & **[dm700-devs](https://github.com/dm700-devs)** — `camellia` camera HAL / sensor bring-up and **LineageOS `24.0`** (Android `17`) test base.
- **`nisel11`** — **LineageOS `21.0`** (Android `14`) test base.
- **`Orbit83`** — **ArrowOS `13.1ext`** (Android `13`) and **ColorOSPro-ID ext1** (Android `17`) test bases.
- **`@socialtistic`** — Suggesting the module and early community testing.
- **[LineageOS](https://github.com/LineageOS)** / **[VoltageOS](https://github.com/VoltageOS)** — `extract-utils`, permission templates, and Android `17` camera references.
- **[Magisk](https://github.com/topjohnwu/Magisk)** / **[KernelSU](https://github.com/tiann/KernelSU)** / **BakaSU** / **[APatch](https://github.com/bmax121/APatch)** / **[Hybrid Mount](https://github.com/Hybrid-Mount/meta-hybrid_mount)** / **[meta-overlayfs](https://github.com/KernelSU-Modules-Repo/meta-overlayfs)** — Root & mounting frameworks.
