#!/usr/bin/env bash
# Génère le dossier android/ (si absent) et ajoute les permissions Bluetooth.
set -e
cd "$(dirname "$0")/.."

if [ ! -d android ]; then
  flutter create --platforms=android --org ma.bonpro --project-name bon_pro .
  rm -rf test
fi

M=android/app/src/main/AndroidManifest.xml
if ! grep -q BLUETOOTH_CONNECT "$M"; then
  sed -i 's#<application#<uses-permission android:name="android.permission.BLUETOOTH"/>\n    <uses-permission android:name="android.permission.BLUETOOTH_ADMIN"/>\n    <uses-permission android:name="android.permission.BLUETOOTH_CONNECT"/>\n    <uses-permission android:name="android.permission.BLUETOOTH_SCAN"/>\n    <uses-permission android:name="android.permission.ACCESS_FINE_LOCATION"/>\n    <uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION"/>\n    <application#' "$M"
fi
sed -i 's#android:label="[^"]*"#android:label="Bon Pro"#' "$M"
echo "Android OK"
