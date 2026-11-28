
#pass in seconds to flash for
if [ $# -eq 0 ]; then # no args
 nsec=10
else
 nsec=$1
fi

# Resolve an LED directory from one or more candidate names.
# Newer OpenWrt (21.02+) dropped the vendor/board prefix from LED labels:
#   "tp-link:green:qss" -> "green:qss" ,  "ea8300:white:wps" -> "white:wps"
# So try each candidate verbatim first, then retry matching only the part after the
# first colon, which covers both the prefixed and unprefixed spellings.
find_led() {
 for n in "$@"; do
  if [ -d "/sys/class/leds/$n" ]; then echo "/sys/class/leds/$n"; return; fi
 done
 for n in "$@"; do
  for d in /sys/class/leds/*"${n#*:}"; do
   if [ -d "$d" ]; then echo "$d"; return; fi
  done
 done
}

if cat /sys/firmware/devicetree/base/model | grep -q "TP-Link Archer C7 v2"; then
echo "C7 v2"
led=`find_led "tp-link:green:qss" "green:qss"`
fi
if cat /sys/firmware/devicetree/base/model | grep -q "TP-Link Archer C7 v4"; then
echo "C7 v4"
led=`find_led "tp-link:green:wps" "green:wps"`
fi
if cat /sys/firmware/devicetree/base/model | grep -q "TP-Link Archer C7 v5"; then
echo "C7 v5"
led=`find_led "tp-link:green:wps" "green:wps"`
fi
if cat /sys/firmware/devicetree/base/model | grep -q "TP-Link Archer A7 v5"; then
echo "A7 v5"
led=`find_led "tp-link:green:wps" "green:wps"`
fi

if cat /sys/firmware/devicetree/base/model | grep -q "Linksys EA8300"; then
echo "EA8300"
led=`find_led "ea8300:white:wps" "white:wps"`
linksysled=`find_led "ea8300:white:linksys" "white:linksys"`
if [ -n "$linksysled" ]; then echo none > $linksysled/trigger; fi
fi

if cat /sys/firmware/devicetree/base/model | grep -q "Linksys MR8300"; then
echo "MR9000"
led=`find_led "green:panel"`
fi

if cat /sys/firmware/devicetree/base/model | grep -q "COMFAST CF-EW72"; then
echo "EW72"
led=`find_led "cf-ew72:blue:wlan" "blue:wlan"`
fi

if cat /sys/firmware/devicetree/base/model | grep -q "Compex WPJ419 Haas"; then
echo "IPQ4019 Haas"
led=`find_led "green:wlan"`
fi

if cat /sys/firmware/devicetree/base/model | grep -q "Wavlink WL-WN531A6"; then
echo "Jetstream"
led=`find_led "blue:wifi2g"`
fi
if cat /sys/firmware/devicetree/base/model | grep -q "Xiaomi Redmi Router AC2100"; then
echo "Redmi"
led=`find_led "white:status"`
fi

if cat /sys/firmware/devicetree/base/model | grep -q "Xiaomi AX3600"; then
echo "AX3600"
led=`find_led "blue:aiot"`
fi

if cat /sys/firmware/devicetree/base/model | grep -q "Linksys E8450"; then
echo "Belkin RT3200 or Linksys E8450"
led=`find_led "inet:blue" "blue:inet"`
fi

if cat /sys/firmware/devicetree/base/model | grep -q "WRTQ-329ACN"; then
echo "Luma"
led="none"
echo "flashing luma led ring for 2x$nsec sec"
for i in $(seq 0 $nsec); do
 i2cset -y 2 0x48 3 5 12 0 i # set luma led ring to solid purple bright
 sleep 1
 i2cset -y 2 0x48 3 5 1 0 i # set luma led ring to solid purple dim
 sleep 1
done
fi

if [ -z "$led" ]; then
 echo "no LED found for this model - available: `ls /sys/class/leds/ 2>/dev/null | tr '\n' ' '`"
elif [ "$led" != "none" ]; then
echo "flashing led $led for 2x$nsec sec"
echo none > $led/trigger
for i in $(seq 0 $nsec); do
 echo 1 > $led/brightness
 sleep 1
 echo 0 > $led/brightness
 sleep 1
done
fi
