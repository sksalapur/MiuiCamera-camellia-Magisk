# MIUI 14 Camera for `camellia` / `camellian` (Magisk / KernelSU / APatch)

Universal root module packaging stock **MIUI 14 Camera** (`V14.0.6.0.TKSINXM`, Android 13) with runtime/install-time compatibility patches for **Xiaomi Redmi Note 10 5G / Redmi Note 10T 5G / POCO M3 Pro 5G** (`camellia` / `camellian` / `camelliap` / `camellianp`).

**Release:** [v1.0](https://github.com/sksalapur/MiuiCamera-camellia-Magisk/releases/tag/v1.0) · **Support:** [Telegram (`@camellia_builds_by_sks`)](https://t.me/camellia_builds_by_sks)

[![Telegram Support](https://img.shields.io/badge/Telegram_Support-Camellia_Lab-26A5E4?style=for-the-badge&logo=telegram&logoColor=white)](https://t.me/camellia_builds_by_sks)

> [!WARNING]
> **Testing Status (`v1.0`):** Tested only on **`M2103K19I` (`camellia`, India)** running **LineageOS `24.0-20261225-UNOFFICIAL` by the upstream dev ([cristidclxvi](https://github.com/cristidclxvi))** with **Magisk `31.1`**. **Not tested on other devices/variants** (`M2103K19C`, `M2103K19G`, `M2103K19PI`, `M2103K19PG`), **other custom ROMs**, **Android 13–16**, **KernelSU**, or **APatch**. You are welcome to test on your setup and report results (with `logcat -b all` + `dmesg` if anything fails) in [Telegram (`@camellia_builds_by_sks`)](https://t.me/camellia_builds_by_sks) or GitHub Issues.

> [!IMPORTANT]
> **There is no standalone "48 MP driver" in this module.** The actual 48 MP sensor/ISP driver and HAL live in your ROM's `/vendor` partition (`530+` tightly coupled vendor files) and kernel. This module supplies only the `system_ext` MIUI Camera app, 5 Xiaomi JNI/ISP helper libraries, permissions, `device_features` XMLs, properties, SELinux rules, and flash-time patchers. Your ROM must already ship a MIUI 14-compatible MediaTek `camellia` `/vendor` camera HAL (`vendor.mediatek.hardware.camera.isphal@1.0`).

> [!WARNING]
> **Do NOT flash on VoltageOS 6.4+ or Project Infinity X 4.3+ by `@sksalapur`** — MIUI 14 Camera is already built in natively.

---

## Verified Live Test Results

Tested live on **`M2103K19I` (`camellia`, India)** running **LineageOS `24.0-20261225-UNOFFICIAL`** (Android `17`, SDK `37`, Linux `4.14.357-openela`, private release key `u:r:priv_app_36:s0`), rooted with **Magisk `31.1`**, SELinux **`Enforcing`**:

| Feature | Result | Observed Output / Notes |
| --- | --- | --- |
| **Rear 1× Photo (12 MP)** | **PASS** | `2992×4000` (`3.03 MB`) |
| **Rear 48 MP Photo** | **PASS** | `6000×8000` (`48.0 MP`, `8.53 MB`) |
| **Rear Portrait** | **PASS** | `2992×4000` (`7.89 MB`) |
| **Front Photo & Portrait** | **PASS** | `2448×3264` (`8.0 MP`) |
| **10× Zoom Capture** | **PASS** | `0` crashes with `vendor.camera.sensesr.bypass=1` (`6.8 MB` saved in `1,032 ms`, `algo=30 ms`) |
| **Video (1080p @ 30 fps)** | **PASS** | `1080×1920`, `avc1`, `30.01–30.04 fps`, `21.5–24.6 Mbps` |
| **Slow-Motion (`HSR_120`)** | **PASS** | `720×1280` (`tkhd` `1280×720` rotated 90°), `avc1`, **`118.63 fps`** (`1,216` frames / `10.250 s`), **`0/1,215` duplicate frames**, `17.80 Mbps`, `48 kHz` stereo AAC (`256 kbps`), `com.android.capture.fps=120.0` & `com.xiaomi.slow_moment` present |
| **Mode-Switch Preview Delay** | **FIXED** | `RefBase` `CallStack` unwind lines dropped from **`23,710` → `2`** via surgical `/vendor/lib64/libutils.so` patch (eliminates `4.5–7.5 s` blur stall on `userdebug` ROMs) |
| **Dual-Camera Coexistence** | **PASS** | Built-in `Aperture` / stock camera stays untouched |

---

## Compatibility & Test Matrix

| Target | Status | Notes |
| --- | --- | --- |
| `M2103K19I` (`camellia`) — LineageOS 24.0 + **Magisk 31.1** | **Tested** | Primary verification environment above |
| `KernelSU` / `APatch` module loading | **Unverified** | Rules & scripts follow universal raw format; test and report logs |
| Android `13–16` ROMs | **Experimental** | `patch_vtable` handles A13 (`+0x158`/`+0x150`) and dynamic A14–17+ offsets |
| `M2103K19C` / `M2103K19G` / `M2103K19PI` / `M2103K19PG` | **Unverified** | Supported in `customize.sh` device check |
| Other MT6833 `camellia` custom ROMs | **Experimental** | Requires `camerahalserver`, `isphal@1.0`, and `libxml2.so` |

---

## How It Works

1. **Dynamic `libgui.so` `Surface::connect` vtable patcher (`src/patch_vtable.c` → `bin/patch_vtable`):**
   - Static `aarch64` ELF patcher run at flash time against the target ROM's `/system/lib64/libgui.so` (supports both `SHT_ANDROID_RELA` APS2 packed relocations with signed SLEB128 offsets and standard `SHT_RELA`).
   - Restores native Android 13 offsets (`+0x158` / `+0x150`) when present, or dynamically resolves `_ZN7android7Surface7connectEi` inside `_ZTVN7android7SurfaceE` on Android 14–17+ (e.g., `+0xb8` on Android 17 `cp2a`) and patches `libcamera_algoup_jni.xiaomi.so`, `libcamera_mianode_jni.xiaomi.so`, and `libcamera_ispinterface_jni.xiaomi.so` in place.
2. **Conditional `userdebug` `RefBase` stall bypass (`src/patch_refbase.c` → `bin/patch_refbase`):**
   - Checks `/vendor/lib64/libutils.so` for `CallStack::logStackInternal`.
   - On `user` builds or ROMs where CallStack is compiled out (e.g., VoltageOS `6.4`), it skips cleanly (`rc=10`) and touches nothing.
   - On `userdebug` builds that keep `ANDROID_UTILS_CALLSTACK_ENABLED=1` (e.g., LineageOS `24.0`), it patches a copy in `$MODPATH/system/vendor/lib64/libutils.so` (`u:object_r:same_process_hal_file:s0`) so `libmialgoengine.so` session teardown no longer runs thousands of `~27–30 ms` DWARF stack unwinds on every mode switch.
3. **APK-side `StreamConfigurationMap` compatibility (`CameraConstructCompat.smali`):**
   - Dynamically dispatches `15`/`18`/`21`/`22`-arg `StreamConfigurationMap.<init>` constructors inside `classes2.dex` so **no ROM-side `frameworks/base` patch is required**.
4. **`10×` zoom `8BclError` crash fix (`system.prop` + `device_features`):**
   - Sets `vendor.camera.sensesr.bypass=1` and `support_super_resolution=false`. On the `r32p1-01eac0` Mali DDK, `libsdk_sr.so` (`SMF_x8_0_s4_cam_ov48b.model`) fails with `BCL_OCL_INVALID_BINARY` (`253`) and throws an uncaught `8BclError` at `10×` zoom; `support_super_resolution=false` alone does not prevent it.
5. **Permissions & SELinux (`privapp-permissions-miuicamera.xml` & `sepolicy.rule`):**
   - Includes `android.permission.SYSTEM_CAMERA` in `privapp-permissions-miuicamera.xml` (required when `ro.control_privapp_permissions=enforce`).
   - Ships raw expanded SELinux rules covering `priv_app`, `priv_app_36` (non-testkey Android 16/17 ROMs), `platform_app_36` (testkey ROMs without `seapp_contexts` overrides), and `mtk_hal_camera proc_stat`.
6. **Lifecycle scripts (`post-fs-data.sh`, `service.sh`, `uninstall.sh`):**
   - Idempotently merges `com.android.camera` into `persist.vendor.camera.privapp.list` without overwriting existing camera apps, grants default runtime permissions after boot, and cleans up `persist.vendor.camera.privapp.list` on uninstall.

---

## Requirements

- **Device:** `camellia` / `camellian` / `camelliain` / `camelliagl` / `camelliacn` / `camelliap` / `camellianp` (`arm64`)
- **Root:** Magisk (tested on `31.1`), KernelSU, or APatch
- **Host ROM:** ships a MIUI 14-compatible MT6833 `/vendor` camera HAL (`camerahalserver`, `vendor.mediatek.hardware.camera.isphal@1.0`) and `/system/lib64/libxml2.so`

## Installation & Uninstall

1. Download `MiuiCamera-camellia-Magisk-KSU-v1.0.zip` (and `SHA256SUMS.txt`) from the [Releases](https://github.com/sksalapur/MiuiCamera-camellia-Magisk/releases/tag/v1.0) page.
2. Flash the zip in **Magisk** / **KernelSU** / **APatch** Manager.
3. Reboot and launch **Camera** (your ROM's built-in camera app remains intact).
4. **Upgrading:** Flash the newer zip directly over the previous version and reboot.
5. **Uninstall:** Remove the module in your root manager and reboot (`uninstall.sh` removes `com.android.camera` from `persist.vendor.camera.privapp.list`).

> [!NOTE]
> **Known harmless log noise on `4.14` ROMs:** `dmabuf:` (`u:object_r:unlabeled:s0`) `{ getattr }` and `qemu_hw_prop` `{ read }` AVC lines appear in `dmesg` on LineageOS `24.0`; they did not block any tested capture mode.

> [!TIP]
> **Note for ROM maintainers:** If you bake MIUI 14 Camera directly into a custom ROM tree, prefer compiling `/vendor/lib64/libutils.so` with `ANDROID_UTILS_CALLSTACK_ENABLED=0` on `userdebug` builds, set `vendor.camera.sensesr.bypass=1`, and keep `android.permission.SYSTEM_CAMERA` in `privapp-permissions-miuicamera.xml`.

> [!WARNING]
> **Cross-ROM flashing tip (`6.6` → `4.14`):** When moving from a `6.6` kernel ROM back to a `4.14` ROM (e.g., LineageOS `24.0`), follow that ROM's `INSTALL.md` strictly: flash its `boot.img` to your active slot, reboot into **its own** recovery, Format Data first, and sideload inside that recovery (sideloading from a different recovery after wiping `/metadata` can leave stale Virtual A/B `-cow` snapshots).

---

## Repository Contents

This public repository tracks **only** the open-source patcher code (`src/`), module scripts, SELinux rules, XML/text configs, and documentation. Proprietary Xiaomi binaries (`MiuiCamera.apk` and `system/system_ext/lib64/*.so`), compiled helper binaries (`bin/`), release archives (`*.zip`), and `SHA256SUMS.txt` are intentionally excluded via `.gitignore`. Grab the ready-to-flash zip from **GitHub Releases**.

---

## Credits & Acknowledgments

- **Xiaomi / MediaTek (`V14.0.6.0.TKSINXM`)** — Stock MIUI 14 Camera APK, Xiaomi JNI/ISP libraries, and `device_features` configs.
- **[cristidclxvi](https://github.com/cristidclxvi)** & **[dm700-devs](https://github.com/dm700-devs)** — `camellia` camera HAL / sensor bring-up and LineageOS `24.0` test base.
- **[LineageOS](https://github.com/LineageOS)** — `extract-utils` tooling and permission templates.
- **[VoltageOS](https://github.com/VoltageOS)** — Android `17` camera integration reference.
- **[Magisk](https://github.com/topjohnwu/Magisk)** / **[KernelSU](https://github.com/tiann/KernelSU)** / **[APatch](https://github.com/bmax121/APatch)** — Root module frameworks.
