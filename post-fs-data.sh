#!/system/bin/sh
# Merge com.android.camera into persist.vendor.camera.privapp.list without
# overwriting existing entries (e.g. org.lineageos.aperture or GCam).

PKG="com.android.camera"
PROP="persist.vendor.camera.privapp.list"
CUR="$(getprop "$PROP")"

case ",$CUR," in
  *,"$PKG",*)
    ;;
  *)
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
    ;;
esac

# Ensure Build.DEVICE matches com.mi.device.Camellia before zygote64 starts.
# Port ROMs (e.g. ColorOS 17 with ro.product.device=OP64D7L1) or spoofed setups
# otherwise fail OooO0OO.OooO0O0 reflection and close after 3 seconds.
DEV="$(getprop ro.product.device)"
case "$DEV" in
  camellia|camellian|camelliain|camelliagl|camelliacn|camelliap|camellianp)
    ;;
  *)
    if command -v resetprop >/dev/null 2>&1; then
      resetprop ro.product.device camellia
    fi
    ;;
esac
