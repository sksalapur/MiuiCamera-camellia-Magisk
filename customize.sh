#!/system/bin/sh
# MIUI 14 Camera for camellia / camellian — Magisk / KernelSU / APatch installer
SKIPUNZIP=0

ui_print "***********************************************"
ui_print "  MIUI 14 Camera for camellia / camellian      "
ui_print "  v2.0 (unified ROM + port compatibility)      "
ui_print "  by @sksalapur                                "
ui_print "***********************************************"

if [ "$ARCH" != "arm64" ]; then
  abort "! Unsupported architecture: $ARCH (arm64 required)"
fi

# KernelSU / APatch metamodule check (warn only — never abort or auto-bundle,
# since users choose their own metamodule and Magisk/older forks mount natively).
if { [ "$KSU" = "true" ] || [ "$APATCH" = "true" ]; } && [ ! -e /data/adb/metamodule ]; then
  ui_print " "
  ui_print "==============================================="
  ui_print "  [!] WARNING: MOUNT METAMODULE NOT FOUND [!]"
  ui_print "==============================================="
  ui_print "  No /data/adb/metamodule detected on this"
  ui_print "  KernelSU / BakaSU / APatch setup."
  ui_print " "
  ui_print "  This module REQUIRES a mount metamodule:"
  ui_print "    - Hybrid Mount   (recommended on KSU/BakaSU)"
  ui_print "    - meta-overlayfs (or equivalent)"
  ui_print " "
  ui_print "  Without it, /system_ext and /product WILL"
  ui_print "  NOT mount, and MIUI Camera will NOT appear"
  ui_print "  or replace the existing camera app."
  ui_print " "
  ui_print "  ACTION: Install Hybrid Mount / meta-overlayfs,"
  ui_print "  reboot once, then re-flash this module."
  ui_print "==============================================="
  ui_print " "
fi

# Detect device codename across vendor/odm/bootimage/system props so port ROMs
# (which override ro.product.device to a donor phone like OP64D7L1) and spoofed
# setups still pass when /vendor belongs to the camellia family.
DEV=""
CHECKED=""
for prop in \
  ro.product.vendor.device \
  ro.product.odm.device \
  ro.product.bootimage.device \
  ro.product.device \
  ro.build.product; do
  val="$(getprop "$prop")"
  [ -n "$val" ] && CHECKED="${CHECKED}${prop}=${val} "
  case "$val" in
    camellia|camellian|camelliain|camelliagl|camelliacn|camelliap|camellianp)
      DEV="$val"
      ui_print "- Device detected: $DEV (via $prop)"
      break
      ;;
  esac
done
# Port ROMs like ColorOS 17 override ALL runtime ro.product.*.device props
# via my_manifest/build.prop while /vendor/build.prop retains camellia.
if [ -z "$DEV" ] && [ -r /vendor/build.prop ]; then
  VDEV="$(grep -m1 '^ro\.product\.vendor\.device=' /vendor/build.prop | cut -d= -f2 | tr -d '\r')"
  VFPR="$(grep -m1 '^ro\.vendor\.build\.fingerprint=' /vendor/build.prop | cut -d= -f2 | tr -d '\r')"
  [ -n "$VDEV" ] && CHECKED="${CHECKED}vendor.prop.device=${VDEV} "
  case "$VDEV" in
    camellia|camellian|camelliain|camelliagl|camelliacn|camelliap|camellianp)
      DEV="$VDEV"
      ui_print "- Device detected: $DEV (via /vendor/build.prop)"
      ;;
    *)
      case "$VFPR" in
        */camellia/*|*/camellian/*|*/camelliain/*|*:camellia/*)
          DEV="camellia"
          ui_print "- Device detected: $DEV (via /vendor/build.prop fingerprint)"
          ;;
      esac
      ;;
  esac
fi
if [ -z "$DEV" ]; then
  PLAT="$(getprop ro.board.platform)"
  [ -n "$PLAT" ] && CHECKED="${CHECKED}ro.board.platform=${PLAT}"
  abort "! Unsupported device (${CHECKED:-no device props found}) — only camellia family supported"
fi

SDK="$(getprop ro.build.version.sdk)"
REL="$(getprop ro.build.version.release)"
ui_print "- Android version: ${REL:-?} (SDK ${SDK:-?})"
if [ -n "$SDK" ] && [ "$SDK" -lt 36 ] 2>/dev/null; then
  ui_print "! NOTE: Verified on LOS 24.0 (A17), LOS 21.0 (A14), ArrowOS 13.1 (A13),"
  ui_print "! and ColorOSPro-ID ext1 (A17, Orbit83). Other ROMs/ports are untested."
fi

# Sanity check: the actual 48MP sensor/ISP HAL lives in /vendor
if [ ! -e /vendor/bin/hw/camerahalserver ] && [ ! -e /vendor/lib64/hw/camera.mt6833.so ]; then
  ui_print "! WARNING: MT6833 camera HAL not found on /vendor!"
  ui_print "! This module only provides the MIUI Camera app + JNI layer,"
  ui_print "! NOT the kernel/vendor 48MP sensor driver."
fi

if [ ! -e /vendor/lib64/vendor.mediatek.hardware.camera.isphal@1.0.so ] && \
   [ ! -e /vendor/lib64/vendor.mediatek.hardware.camera.isphal-V1-ndk.so ]; then
  ui_print "! WARNING: vendor.mediatek.hardware.camera.isphal not found on /vendor."
  ui_print "! 48MP / MIUI ISP features require a MIUI 14-compatible /vendor HAL."
fi

# Replace any pre-existing MiuiCamera cleanly (e.g. port ROMs like ColorOSPro-ID ext1
# that bundle a mismatched Leica MiuiCamera APK missing mianode/ispinterface, or
# any ROM/port that already ships a MiuiCamera package).
EXISTING_CAM=""
for camdir in \
  /system_ext/priv-app/MiuiCamera \
  /product/priv-app/MiuiCamera \
  /system/priv-app/MiuiCamera; do
  if [ -d "$camdir" ]; then
    EXISTING_CAM="${EXISTING_CAM}  ${camdir}"
  fi
done
# Also detect a pre-existing com.android.camera APK path if pm is available
if [ -z "$EXISTING_CAM" ] && command -v pm >/dev/null 2>&1; then
  PMPATH="$(pm path com.android.camera 2>/dev/null | head -n 1 | cut -d: -f2)"
  case "$PMPATH" in
    /system/*|/system_ext/*|/product/*)
      EXISTING_CAM="  ${PMPATH%/*}"
      ;;
  esac
fi

ALREADY_INSTALLED=0
if [ -f /data/adb/modules/camellia_miuicamera/system/system_ext/priv-app/MiuiCamera/MiuiCamera.apk ] || \
   [ -f /data/adb/modules/camellia_miuicamera/system_ext/priv-app/MiuiCamera/MiuiCamera.apk ]; then
  ALREADY_INSTALLED=1
fi

if [ "$ALREADY_INSTALLED" = "0" ] && [ -n "$EXISTING_CAM" ]; then
  ui_print " "
  ui_print "==============================================="
  ui_print "  [!] NOTICE: EXISTING MiuiCamera DETECTED [!]"
  ui_print "==============================================="
  ui_print "  Found existing MiuiCamera package at:"
  for camdir in $EXISTING_CAM; do
    ui_print "    - $camdir"
  done
  ui_print " "
  ui_print "  Installing this module WILL REPLACE that"
  ui_print "  existing APK (e.g. Leica Camera on"
  ui_print "  ColorOSPro-ID ext1 or another port ROM)"
  ui_print "  with stock camellia MIUI 14 Camera"
  ui_print "  (4.5.003000.2) after reboot."
  ui_print " "
  ui_print "  Note: VoltageOS 6.4+ & Infinity X 4.3+ by"
  ui_print "  @sksalapur already ship stock MiuiCamera."
  ui_print "==============================================="
  ui_print " "
  REPLACE=""
  if [ -d /system_ext/priv-app/MiuiCamera ]; then
    REPLACE="/system/system_ext/priv-app/MiuiCamera"
  fi
  if [ -d /product/priv-app/MiuiCamera ]; then
    REPLACE="${REPLACE:+${REPLACE}
}/system/product/priv-app/MiuiCamera"
  fi
  if [ -d /system/priv-app/MiuiCamera ]; then
    REPLACE="${REPLACE:+${REPLACE}
}/system/priv-app/MiuiCamera"
  fi
  rm -f /data/system/package_cache/*/*MiuiCamera* 2>/dev/null || true
elif [ "$ALREADY_INSTALLED" = "1" ] && [ -n "$EXISTING_CAM" ]; then
  ui_print "- Updating existing camellia_miuicamera installation."
  rm -f /data/system/package_cache/*/*MiuiCamera* 2>/dev/null || true
fi

# Auto-patch the 3 Xiaomi JNI libraries for this ROM's exact /system/lib64/libgui.so
PATCHER="$MODPATH/bin/patch_vtable"
LIBGUI="/system/lib64/libgui.so"
LIB64_DIR="$MODPATH/system/system_ext/lib64"

if [ ! -f "$LIBGUI" ]; then
  abort "! $LIBGUI not found — cannot adapt Surface::connect vtable!"
fi

chmod 0755 "$PATCHER"
ui_print "- Inspecting $LIBGUI & patching Xiaomi JNI vtable slots..."
PATCH_LOG="${TMPDIR:-/dev/tmp}/patch_vtable.log"
"$PATCHER" "$LIBGUI" "$LIB64_DIR" >"$PATCH_LOG" 2>&1
RC=$?
if [ -f "$PATCH_LOG" ]; then
  while IFS= read -r line; do
    ui_print "  $line"
  done < "$PATCH_LOG"
  rm -f "$PATCH_LOG"
fi
if [ "$RC" -ne 0 ]; then
  abort "! Failed to patch Xiaomi JNI vtable slots against $LIBGUI (rc=$RC)."
fi

# On userdebug ROMs (e.g. LineageOS 24.0) where /vendor/lib64/libutils.so
# enables CallStack unwinding inside RefBase::~RefBase(), libmialgoengine.so
# triggers 4.5-7.5s mode-switch stalls. Patch a copy of the target ROM's own
# /vendor/lib64/libutils.so ONLY when CallStack::logStackInternal is present
# and the exact pattern matches.
RB_PATCHER="$MODPATH/bin/patch_refbase"
LIBUTILS="/vendor/lib64/libutils.so"
LIBUTILS_OUT_DIR="$MODPATH/system/vendor/lib64"
if [ -f "$LIBUTILS" ] && [ -f "$RB_PATCHER" ]; then
  chmod 0755 "$RB_PATCHER"
  mkdir -p "$LIBUTILS_OUT_DIR"
  RB_LOG="${TMPDIR:-/dev/tmp}/patch_refbase.log"
  "$RB_PATCHER" "$LIBUTILS" "$LIBUTILS_OUT_DIR/libutils.so" >"$RB_LOG" 2>&1
  RB_RC=$?
  if [ -f "$RB_LOG" ]; then
    while IFS= read -r line; do
      ui_print "  $line"
    done < "$RB_LOG"
    rm -f "$RB_LOG"
  fi
  if [ "$RB_RC" -ne 0 ]; then
    rm -rf "$MODPATH/system/vendor"
    if [ "$RB_RC" -ne 10 ]; then
      ui_print "! NOTE: Skipping vendor libutils RefBase patch (rc=$RB_RC); leaving system untouched."
    fi
  else
    ui_print "- Applied surgical vendor libutils RefBase CallStack bypass."
  fi
fi

# Clean up temporary installer binaries
rm -rf "$MODPATH/bin" "$MODPATH/src"

# Copy matching device_features XML if ROM uses a variant codename (e.g. camelliain)
DF_DIR="$MODPATH/system/product/etc/device_features"
if [ ! -f "$DF_DIR/${DEV}.xml" ]; then
  case "$DEV" in
    camellian*)
      cp -f "$DF_DIR/camellian.xml" "$DF_DIR/${DEV}.xml"
      ui_print "- Added device_features/${DEV}.xml (from camellian.xml)"
      ;;
    camellia*)
      cp -f "$DF_DIR/camellia.xml" "$DF_DIR/${DEV}.xml"
      ui_print "- Added device_features/${DEV}.xml (from camellia.xml)"
      ;;
  esac
fi

# Check required host system lib
if [ ! -f /system/lib64/libxml2.so ] && [ ! -f /system_ext/lib64/libxml2.so ]; then
  ui_print "! WARNING: libxml2.so not found in /system or /system_ext."
  ui_print "! libcamera_mianode_jni.xiaomi.so requires libxml2.so."
fi

# On ROMs whose vendor_file_contexts omits /vendor/lib64/libsdk_sr.so (e.g.
# ArrowOS 13.1), it falls back to vendor_file instead of same_process_hal_file,
# causing dlopen("libmialgoengine.so") to fail on launch. Append the narrowest
# needed rules only when that mislabel is actually present on the target ROM.
if [ -f /vendor/lib64/libsdk_sr.so ]; then
  SDK_CTX="$(ls -Z /vendor/lib64/libsdk_sr.so 2>/dev/null)"
  case "$SDK_CTX" in
    *:vendor_file:*)
      if ! grep -q '^allow platform_app vendor_file file ' "$MODPATH/sepolicy.rule"; then
        cat >> "$MODPATH/sepolicy.rule" <<'EOF'

# ── Conditional fallback (appended at install time) ────────────────────────
# /vendor/lib64/libsdk_sr.so was labeled vendor_file instead of
# same_process_hal_file on this ROM.
allow platform_app vendor_file file { read open getattr map execute }
allow priv_app vendor_file file { read open getattr map execute }
EOF
        ui_print "- Detected mislabeled vendor libsdk_sr.so (vendor_file); added SELinux fallback."
      fi
      ;;
  esac
fi

# On ROMs where vendor.camera.sensesr.bypass is missing from vendor_property_contexts
# (e.g. ColorOS 17), it defaults to vendor_default_prop, silently preventing
# libsdk_sr.so from reading bypass=1 and causing uncaught 8BclError SIGABRT on 10x zoom.
if [ -f /vendor/etc/selinux/vendor_property_contexts ] && \
   ! grep -qE '^vendor\.camera(\.sensesr|\.\*|[[:space:]])' /vendor/etc/selinux/vendor_property_contexts; then
  if ! grep -q '^allow priv_app_36 vendor_default_prop file ' "$MODPATH/sepolicy.rule"; then
    cat >> "$MODPATH/sepolicy.rule" <<'EOF'

# ── Conditional fallback (appended at install time) ────────────────────────
# vendor.camera.sensesr.bypass falls back to vendor_default_prop on this ROM.
allow priv_app vendor_default_prop file { read open getattr map }
allow priv_app_36 vendor_default_prop file { read open getattr map }
allow platform_app vendor_default_prop file { read open getattr map }
allow platform_app_36 vendor_default_prop file { read open getattr map }
EOF
    ui_print "- Added vendor_default_prop read fallback for sensesr.bypass=1."
  fi
fi

# Permissions & SELinux file contexts
set_perm_recursive "$MODPATH" 0 0 0755 0644
set_perm_recursive "$MODPATH/system/system_ext" 0 0 0755 0644 u:object_r:system_file:s0
set_perm_recursive "$MODPATH/system/system_ext/lib64" 0 0 0755 0644 u:object_r:system_lib_file:s0
[ -f "$MODPATH/system/vendor/lib64/libutils.so" ] && set_perm "$MODPATH/system/vendor/lib64/libutils.so" 0 0 0644 u:object_r:same_process_hal_file:s0
set_perm_recursive "$MODPATH/system/product" 0 0 0755 0644 u:object_r:system_file:s0
set_perm "$MODPATH/post-fs-data.sh" 0 0 0755
set_perm "$MODPATH/service.sh" 0 0 0755
set_perm "$MODPATH/uninstall.sh" 0 0 0755

ui_print "- Done! Reboot to activate MIUI 14 Camera."
ui_print "- TIP: If Magisk prints 'Unable to find preinit dir', wait ~1 min"
ui_print "  after boot and toggle/re-enable the module once so sepolicy.rule loads."
ui_print "- NOTE: On ROMs with non-testkey platform signing, check"
ui_print "  logcat for AVC denials if opening 48MP/Portrait fails."
