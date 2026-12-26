#!/usr/bin/env bash
set -euo pipefail

CONFIG_FILE="${MYKET_CONFIG_FILE:-myket.test.json}"

if [[ ! -f "$CONFIG_FILE" ]]; then
  echo "Missing $CONFIG_FILE"
  echo "Copy myket.test.json.example to myket.test.json and add your Myket RSA public key."
  exit 1
fi

if ! command -v flutter >/dev/null 2>&1; then
  echo "Flutter was not found in PATH."
  exit 1
fi

flutter build apk --release --dart-define-from-file="$CONFIG_FILE"
