#!/system/bin/sh
# Work around 4.19 SUSFS kernels (e.g. XCODEv3 on ColorOS 17) that silently
# skip mounts with mnt_id >= 2000000000 (DEFAULT_SUS_MNT_ID) for app UIDs >= 10000.
# Handles Hybrid-Mount (magic & overlay) and meta-overlayfs; zero-cost no-op
# on Magisk and non-SUSFS kernels.
MODDIR="${0%/*}"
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

if [ -d "$SYS_EXT" ] && command -v nsenter >/dev/null 2>&1; then
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    Z="$(pidof zygote64 2>/dev/null | awk '{print $1}')"
    [ -n "$Z" ] && break
    sleep 1
  done
  if [ -n "$Z" ] && [ -r "/proc/$Z/mountinfo" ]; then
    NEED_FIX=0
    for mp in \
      /system_ext/priv-app/MiuiCamera/MiuiCamera.apk \
      /system_ext/priv-app \
      /system_ext/lib64 \
      /system_ext/etc \
      /system_ext \
      /product/etc/device_features \
      /product/etc \
      /product; do
      MID="$(awk -v p="$mp" '$5 == p {print $1}' "/proc/$Z/mountinfo" | tail -n 1)"
      if is_sus_mid "$MID"; then
        NEED_FIX=1
        break
      fi
    done
    if [ "$NEED_FIX" = "1" ]; then
      # Clear any high-mnt_id overlay/bind covering these paths inside zygote64
      for mp in \
        /system_ext/priv-app/MiuiCamera/MiuiCamera.apk \
        /system_ext/priv-app \
        /system_ext/lib64 \
        /system_ext/etc \
        /system_ext \
        /product/etc/device_features \
        /product/etc \
        /product; do
        MID="$(awk -v p="$mp" '$5 == p {print $1}' "/proc/$Z/mountinfo" | tail -n 1)"
        is_sus_mid "$MID" && nsenter -t "$Z" -m -- umount -l "$mp" 2>/dev/null || true
      done
      if [ -f "$SYS_EXT/priv-app/MiuiCamera/MiuiCamera.apk" ]; then
        if nsenter -t "$Z" -m -- test -f /system_ext/priv-app/MiuiCamera/MiuiCamera.apk 2>/dev/null; then
          nsenter -t "$Z" -m -- mount -o bind,ro "$SYS_EXT/priv-app/MiuiCamera/MiuiCamera.apk" /system_ext/priv-app/MiuiCamera/MiuiCamera.apk 2>/dev/null || true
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
    fi
  fi
fi

# Grant default runtime permissions to MiuiCamera after boot completes
# so non-platform-key installs don't stall on initial launch permissions.
while [ "$(getprop sys.boot_completed)" != "1" ]; do
  sleep 2
done
sleep 5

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
