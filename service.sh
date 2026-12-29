#!/system/bin/sh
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
