#!/system/bin/sh
# Merge com.android.camera into persist.vendor.camera.privapp.list without
# overwriting existing entries (e.g. org.lineageos.aperture or GCam).

PKG="com.android.camera"
PROP="persist.vendor.camera.privapp.list"
CUR="$(getprop "$PROP")"

case ",$CUR," in
  *,"$PKG",*)
    exit 0
    ;;
esac

if [ -z "$CUR" ]; then
  NEW="$PKG"
else
  NEW="$CUR,$PKG"
fi

if command -v resetprop >/dev/null 2>&1; then
  resetprop "$PROP" "$NEW"
else
  setprop "$PROP" "$NEW"
fi
