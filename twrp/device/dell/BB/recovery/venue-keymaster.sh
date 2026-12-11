#!/sbin/sh
set -e
stock=/tmp/venue-stock-system
mkdir -p "$stock"
mount -t ext4 -o ro,noload /dev/block/by-name/system "$stock"
trap 'umount "$stock"' EXIT
LD_LIBRARY_PATH="$stock/lib" /sbin/venue-keymaster
