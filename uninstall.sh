#!/system/bin/sh
# Clear stale PackageManager cache entry so reverting to a stock/baked-in APK
# re-parses cleanly on the next boot.
rm -f /data/system/package_cache/*/*MiuiCamera* 2>/dev/null || true

# Remove com.android.camera from persist.vendor.camera.privapp.list on uninstall.

PKG="com.android.camera"
PROP="persist.vendor.camera.privapp.list"
CUR="$(getprop "$PROP")"
[ -z "$CUR" ] && exit 0

NEW="$(echo "$CUR" | tr ',' '\n' | grep -vx "$PKG" | paste -sd ',' -)"
if command -v resetprop >/dev/null 2>&1; then
  if [ -z "$NEW" ]; then
    resetprop -p --delete "$PROP" 2>/dev/null || resetprop --delete "$PROP" 2>/dev/null || true
  else
    resetprop -p "$PROP" "$NEW" 2>/dev/null || resetprop "$PROP" "$NEW" 2>/dev/null || true
  fi
else
  setprop "$PROP" "$NEW" 2>/dev/null || true
fi
