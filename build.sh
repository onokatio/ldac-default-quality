#!/bin/sh
# module/ を Magisk / KernelSU / APatch でインストールできる zip にまとめる
set -eu
cd "$(dirname "$0")"

ver="$(sed -n 's/^version=//p' module/module.prop)"
out="dist/LDAC-Default-Quality-$ver.zip"

mkdir -p dist
rm -f "$out"
(cd module && zip -X -q -r "../$out" . -x '.*')
echo "$out"
