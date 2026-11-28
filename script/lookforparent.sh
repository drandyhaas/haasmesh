PARENT=0
while [ $PARENT == 0 ]; do
echo "looking for parent..."
i2cset -y 2 0x48 5 5 5 0 i #for luma, spinning purple

#first look to see if I get get an IP from a DHCP server (the hub)
udhcpc -i br-lan -s " " -n -q -R -f -S -t 20 -A 10 &> dhcp.log # wait up to 10s for a lease
grep obtained dhcp.log | grep "192\.168\.2\."
if [ $? -eq 0 ]; then
  myip=`grep obtained dhcp.log | cut -d " " -f 4`
  echo "dhcp gave ip \"${myip}\""
  wget 192.168.2.1/allnodes.txt
  if [ -f allnodes.txt ]; then
    PARENT=2 # I'm the child of a local dhcp server, so I'm a node
    for i in $(seq 2 17) ; do grep -x "192\.168\.2\.$i" allnodes.txt > /dev/null ; if [ $? -eq 1 ]; then echo "192.168.2.$i not found "; myip="192.168.2.${i}"; break; fi; done
    echo "based on allnodes.txt, using ip \"${myip}\""
    wget -O - "http://192.168.2.1/cgi-bin/newhaasnode?newhaasnodeip=${myip}&extra=0" # tell the server about me
    rm -f allnodes.txt
  fi
fi
if [ $PARENT -eq 0 ]; then
  #if we can't get a local IP from DHCP, then maybe we're a hub
  #see if we have an address on WAN interface, like we're plugged into a router/modem

  ifconfig |grep -v Scope |grep -v "192\.168\.2\." | grep -v "127\.0\.0\.1" | grep -c inet > Nips.txt
  if [ `cat Nips.txt` != 0 ]; then
    PARENT=1
    myip="192.168.2.1"
  fi
  rm Nips.txt
fi
rm dhcp.log
echo "PARENT = $PARENT"

if [ $PARENT -eq 1 ]; then
echo "going static as hub"
uci set network.lan.proto='static'
uci set network.lan.ipaddr='192.168.2.1'
uci set network.lan.netmask='255.255.255.0'
uci del network.lan.gateway
uci del network.lan.dns

uci del dhcp.lan.ignore
uci set dhcp.lan.ra='server'
uci set dhcp.lan.limit='230'
uci set dhcp.lan.start='20'
uci set dhcp.lan.dhcpv6='server'
uci set dhcp.lan.leasetime='12h'
uci set dhcp.lan.ra_management='1'
uci set dhcp.lan.force='1'

uci set wireless.ap_2g_1.ssid='HaasMeshWifi'
uci set wireless.ap_5g_1.ssid='HaasMeshWifi'
uci set wireless.ap_5g_2.ssid='HaasMeshWifi'

fi

if [ $PARENT -eq 2 ]; then
echo "going static as satellite"
uci set network.lan.proto='static'
uci set network.lan.ipaddr=$myip
uci set network.lan.netmask='255.255.255.0'
uci set network.lan.gateway='192.168.2.1'
uci set network.lan.dns='192.168.2.1'

uci set dhcp.lan.ignore='1'
uci del dhcp.lan.start
uci del dhcp.lan.limit
uci del dhcp.lan.leasetime
uci del dhcp.lan.force
uci del dhcp.lan.ra
uci del dhcp.lan.dhcpv6
uci del dhcp.lan.ra_management

uci set wireless.ap_2g_1.ssid='HaasMeshWifi'
uci set wireless.ap_5g_1.ssid='HaasMeshWifi'
uci set wireless.ap_5g_2.ssid='HaasMeshWifi'

fi

#if [ $PARENT -eq 0 ]; then exit; fi
done # looping until we find a parent

echo "fixing backhaul mac address(es)" # to stop "received packet on bat0 with own address as source address" warnings
# swconfig-era boards have a single tagged-VLAN backhaul interface called bat_eth.
# Guard on it existing: on a DSA board there is no bat_eth, so "uci get" returns empty,
# "grep ^" then matches EVERY line and we would store a garbage MAC.
batethifname=`uci -q get network.bat_eth.ifname`
if [ -n "$batethifname" ]; then
 batethmac=`ifconfig | grep HW | grep ^${batethifname} |cut -d ":" -f 3-|sed 's% %%g'`
 uci set network.bat_eth.macaddr="00:${batethmac}"
fi
if /root/script/model.sh |grep -q "Wavlink WL-WN531A6"; then
 uci set network.d_lan1.macaddr="00:${batethmac}"
 uci set network.d_lan2.macaddr="00:${batethmac}"
fi
if /root/script/model.sh |grep -q "Xiaomi Redmi Router AC2100"; then
 uci set network.d_lan2.macaddr="00:${batethmac}"
 uci set network.d_lan3.macaddr="00:${batethmac}"
fi
# DSA boards (OpenWrt 21.02+): the backhaul is two physical ports, each with its own
# batadv_hardif, and every DSA port netdev inherits the SAME MAC from the switch.
# Left alone, the batman hardifs share a MAC with the br-lan ports and the kernel logs
# "br-lan: received packet on bat0 with own address as source address" continuously.
# Two points, verified on EA8300 hardware 2026-11-27:
#  - the MAC must be set on the DEVICE section (bh1/bh2), NOT on the batadv_hardif
#    interface section. batadv_hardif.sh declares only elp_interval, hop_penalty,
#    master and throughput_override, so netifd silently drops `option macaddr` there.
#    The old "Linksys E8450" branch set it on network.bat_eth1/bat_eth2, which are
#    batadv_hardif sections, so it never took effect at all.
#  - the two ports need DISTINCT MACs. batman identifies each hardif by its MAC and
#    the two ports face different neighbours, so one address for both is wrong.
# bhsrc is a br-lan port, i.e. one we are NOT overriding, so the derived addresses
# stay tied to the board's real MAC.
bhsrc=""
if /root/script/model.sh |grep -q "Linksys EA8300"; then bhsrc=lan3; fi # backhaul lan1+lan2, br-lan lan3+lan4
if /root/script/model.sh |grep -q "Linksys E8450"; then bhsrc=lan1; fi  # E8450/RT3200: backhaul lan3+lan4, br-lan lan1+lan2
if [ -n "$bhsrc" ] && [ -n "`uci -q get network.bh1`" ] && [ -n "`uci -q get network.bh2`" ]; then
 bhmac=`ifconfig | grep HW | grep ^${bhsrc} |cut -d ":" -f 3-|sed 's% %%g'`
 if [ -n "$bhmac" ]; then
  echo "setting distinct eth backhaul macs on bh1/bh2 from ${bhsrc} (${bhmac})"
  uci set network.bh1.macaddr="00:${bhmac}"
  uci set network.bh2.macaddr="02:${bhmac}"
 else
  echo "WARNING: no MAC readable from ${bhsrc}, leaving backhaul macs alone"
 fi
fi

echo "setting hostname"
myipshort=`echo $myip | cut -f 4 -d . `
uci set system.@system[0].hostname="MaxwellMesh_$myipshort"

uci set luci.sauth.sessiontime='360000' # to change session root auth timeout

echo "committing changes and restarting iface"
uci changes
uci commit
i2cset -y 2 0x48 3 4 2 0 i #for luma, dim solid blue
/etc/init.d/network reload
wifi reload
/etc/init.d/odhcpd restart
/etc/init.d/dnsmasq restart
echo "done finding parent"
i2cset -y 2 0x48 3 5 2 0 i #for luma, dim solid purple

#ip has changed, so may need to be master now
killall alfred
/root/script/myip.sh

ash /etc/rc.local # restart some stuff
