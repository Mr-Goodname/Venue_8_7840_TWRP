#!/system/bin/sh
export LD_LIBRARY_PATH=/sbin
if [ -x /sbin/venue-keymaster ]; then
    mkdir -p /factory
    # TWRP inspects the footer while parsing its partition table.
    for attempt in 1 2 3 4 5; do
        [ -b /dev/block/by-name/factory ] && break
        sleep 1
    done
    mount -t ext4 -o ro,noload /dev/block/by-name/factory /factory
fi
exec /sbin/recovery >> /tmp/twrp-startup.log 2>&1
