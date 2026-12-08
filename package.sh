#!/bin/sh
# Builds GuildLedger-<version>.zip from the version in the .toc.
set -e
cd "$(dirname "$0")"
version=$(sed -n 's/^## Version: *//p' GuildLedger/GuildLedger.toc | tr -d '\r')
out="GuildLedger-$version.zip"
rm -f GuildLedger*.zip
zip -qr "$out" GuildLedger
echo "$out"
