#git clone https://github.com/drandyhaas/haasmesh.git
if [ $# -eq 1 ]; then rm -rf files; else echo "not removing files/";fi
mkdir -p files/etc
cp -r haasmesh/etc/* files/etc/
cp haasmesh/etc/config/wireless_$1 files/etc/config/wireless
cp haasmesh/etc/config/network_$1 files/etc/config/network
mkdir -p files/root; cp -r haasmesh/script files/root/
mkdir -p files/usr/lib/lua/luci/controller/myapp; cp haasmesh/haas_mesh_tab.lua files/usr/lib/lua/luci/controller/myapp/
mkdir -p files/usr/lib/lua/luci/view/myapp; cp haasmesh/monitor_tab.htm files/usr/lib/lua/luci/view/myapp/
mkdir -p files/www/cgi-bin; cp haasmesh/newhaasnode files/www/cgi-bin/
cp -r haasmesh/springy files/www/
cp -r haasmesh/node_modules files/www/
cp haasmesh/dotbottom.html haasmesh/dottop.html files/www/
cp haasmesh/index.html files/www/
mkdir -p files/lib/upgrade/keep.d; cp haasmesh/keep.d/ssh files/lib/upgrade/keep.d/

# ath79 boards need a kernel patch to reach the MTU 1600 the backhaul config asks for.
# The downstream ag71xx driver caps max_frame_len at 1540 -> max_mtu 1516, so netifd's
# "mtu 1600" is refused by the kernel (dmesg: "mtu greater than device maximum") and the
# interface silently stays at 1500. batman-adv needs ~1524 for a full 1500-byte payload,
# so near-full frames from the rest of the mesh are dropped: an MTU black hole that looks
# like a working link (small pings fine, "ping -s 1472" and any bulk transfer fail).
# ath79 boards here are c7v2, c7v5 and ew72 (all use platform/ahb/18100000.wmac); the
# diffconfig test picks up any future one without editing this list.
is_ath79=0
case "$1" in c7v2|c7v5|ew72) is_ath79=1;; esac
if [ -f "haasmesh/etc/config/diffconfig_$1" ] && \
   grep -q '^CONFIG_TARGET_ath79=y' "haasmesh/etc/config/diffconfig_$1"; then is_ath79=1; fi

if [ "$is_ath79" = 1 ]; then
 P=haasmesh/patches/ag71xx-mtu-1600.patch
 if patch -p1 -N --dry-run -s -i "$P" >/dev/null 2>&1; then
  patch -p1 -N -i "$P" && echo "applied $P (ath79 MTU 1600)"
 elif patch -p1 -R --dry-run -s -i "$P" >/dev/null 2>&1; then
  echo "$P already applied, skipping"
 else
  echo "ERROR: $P no longer applies. ath79 eth MTU would silently cap at 1516 and" >&2
  echo "       batman would black-hole full-size frames. Recheck AG71XX_TX_MTU_LEN and" >&2
  echo "       max_frame_len in target/linux/ath79/files/.../ag71xx/ before building." >&2
  exit 1
 fi
fi
