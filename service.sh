#!/system/bin/sh
# Work around 4.19 SUSFS kernels (e.g. XCODEv3 on ColorOSPro-ID ext1) that
# stamp mounts with mnt_id >= 2000000000 (DEFAULT_SUS_MNT_ID) during early boot
# and silently skip them for app UIDs >= 10000. Waits until the kernel stops
# assigning SUS mount IDs (shortly after /sdcard mounts), then cleanly re-mounts
# inside zygote64 with normal mnt_id < 2000000000 and refreshes stale launcher
# icon cache. Zero-cost no-op on Magisk and non-SUSFS kernels.
MODDIR="${0%/*}"
PATH="/system/bin:/system/xbin:/data/adb/ksu/bin:$PATH"
export PATH
CONTENT="$MODDIR"
[ -d "/data/adb/modules/meta-overlayfs/mnt/camellia_miuicamera/system_ext" ] && \
  CONTENT="/data/adb/modules/meta-overlayfs/mnt/camellia_miuicamera"
SYS_EXT="$CONTENT/system_ext"
[ -d "$SYS_EXT" ] || SYS_EXT="$CONTENT/system/system_ext"
PROD="$CONTENT/product"
[ -d "$PROD" ] || PROD="$CONTENT/system/product"

is_sus_mid() {
  case "$1" in
    2[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]) return 0 ;;
  esac
  return 1
}

get_mid() {
  awk -v p="$2" '$5 == p {print $1}' "/proc/$1/mountinfo" | tail -n 1
}

# Wait for boot completion first (needed for pm grant and late SUSFS release).
while [ "$(getprop sys.boot_completed)" != "1" ]; do
  sleep 2
done
sleep 2

if [ -d "$SYS_EXT" ] && command -v nsenter >/dev/null 2>&1; then
  Z="$(pidof zygote64 2>/dev/null | awk '{print $1}')"
  if [ -n "$Z" ] && [ -r "/proc/$Z/mountinfo" ]; then
    MPS="
/system_ext/priv-app/MiuiCamera/MiuiCamera.apk
/system_ext/priv-app/MiuiCamera
/system_ext/priv-app
/system_ext/lib64
/system_ext/etc
/system_ext
/product/etc/device_features
/product/etc
/product
"
    NEED_FIX=0
    for mp in $MPS; do
      MID="$(get_mid "$Z" "$mp")"
      if is_sus_mid "$MID"; then
        NEED_FIX=1
        break
      fi
    done
    if [ "$NEED_FIX" = "1" ]; then
      # On 4.19 SUSFS v2.4.0, mounts remain stamped >= 2000000000 until after
      # /sdcard mounts and ksud completes boot-completed SUSFS setup. Wait for
      # a tiny probe mount to receive a normal mnt_id (< 2000000000).
      PROBE="/data/local/tmp/.mc_mnt_probe"
      mkdir -p "$PROBE" 2>/dev/null || true
      READY=0
      TRIES=0
      while [ "$TRIES" -lt 45 ]; do
        if [ -d /sdcard/Android ] && [ -d "$SYS_EXT/lib64" ]; then
          if nsenter -t "$Z" -m -- mount -t overlay overlay -o "ro,lowerdir=$SYS_EXT/lib64:/system_ext/lib64" "$PROBE" 2>/dev/null; then
            PMID="$(get_mid "$Z" "$PROBE")"
            nsenter -t "$Z" -m -- umount -l "$PROBE" 2>/dev/null || true
            if [ -n "$PMID" ] && ! is_sus_mid "$PMID"; then
              READY=1
              break
            fi
          fi
        fi
        TRIES=$((TRIES + 1))
        sleep 2
      done
      rmdir "$PROBE" 2>/dev/null || true

      if [ "$READY" = "1" ]; then
        # Peel any stacked high-mnt_id overlay/tmpfs/bind mounts inside zygote64
        # (deepest paths first so Hybrid-Mount's tmpfs dir + APK bind both clear).
        for mp in $MPS; do
          TRIES=0
          while [ "$TRIES" -lt 5 ]; do
            MID="$(get_mid "$Z" "$mp")"
            is_sus_mid "$MID" || break
            nsenter -t "$Z" -m -- umount -l "$mp" 2>/dev/null || break
            TRIES=$((TRIES + 1))
          done
        done
        if [ -f "$SYS_EXT/priv-app/MiuiCamera/MiuiCamera.apk" ]; then
          if nsenter -t "$Z" -m -- test -f /system_ext/priv-app/MiuiCamera/MiuiCamera.apk 2>/dev/null; then
            nsenter -t "$Z" -m -- mount -o bind "$SYS_EXT/priv-app/MiuiCamera/MiuiCamera.apk" /system_ext/priv-app/MiuiCamera/MiuiCamera.apk 2>/dev/null || true
            nsenter -t "$Z" -m -- mount -o remount,bind,ro /system_ext/priv-app/MiuiCamera/MiuiCamera.apk 2>/dev/null || true
          else
            nsenter -t "$Z" -m -- mount -t overlay overlay -o "ro,lowerdir=$SYS_EXT/priv-app:/system_ext/priv-app" /system_ext/priv-app 2>/dev/null || true
          fi
        fi
        [ -d "$SYS_EXT/lib64" ] && \
          nsenter -t "$Z" -m -- mount -t overlay overlay -o "ro,lowerdir=$SYS_EXT/lib64:/system_ext/lib64" /system_ext/lib64 2>/dev/null || true
        [ -d "$SYS_EXT/etc" ] && \
          nsenter -t "$Z" -m -- mount -t overlay overlay -o "ro,lowerdir=$SYS_EXT/etc:/system_ext/etc" /system_ext/etc 2>/dev/null || true
        [ -d "$PROD/etc" ] && \
          nsenter -t "$Z" -m -- mount -t overlay overlay -o "ro,lowerdir=$PROD/etc:/product/etc" /product/etc 2>/dev/null || true

        # Restart launcher (and drop stale ColorOS icon cache) so it respawns
        # with the low-mnt_id APK and loads MiuiCamera's built-in launcher icon.
        if [ -f /data/user_de/0/com.android.launcher/databases/app_icons.db ]; then
          rm -f /data/user_de/0/com.android.launcher/databases/app_icons.db* 2>/dev/null || true
          am force-stop com.android.launcher >/dev/null 2>&1 || true
        fi
      fi
    fi
  fi
fi

# Grant default runtime permissions to MiuiCamera after boot completes
# so non-platform-key installs don't stall on initial launch permissions.
sleep 3

PKG="com.android.camera"
pm path "$PKG" >/dev/null 2>&1 || exit 0

for perm in \
  android.permission.CAMERA \
  android.permission.RECORD_AUDIO \
  android.permission.ACCESS_FINE_LOCATION \
  android.permission.ACCESS_COARSE_LOCATION \
  android.permission.READ_MEDIA_IMAGES \
  android.permission.READ_MEDIA_VIDEO \
  android.permission.READ_MEDIA_AUDIO \
  android.permission.READ_MEDIA_VISUAL_USER_SELECTED \
  android.permission.READ_EXTERNAL_STORAGE \
  android.permission.WRITE_EXTERNAL_STORAGE \
  android.permission.ACCESS_MEDIA_LOCATION \
  android.permission.BLUETOOTH_CONNECT \
  android.permission.BLUETOOTH_SCAN \
  android.permission.BLUETOOTH_ADVERTISE; do
  pm grant "$PKG" "$perm" >/dev/null 2>&1 || true
done
