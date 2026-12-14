#!/usr/bin/env bash
# Cài phụ thuộc Node của bộ vẽ sơ đồ (chỉ elkjs, phiên bản ghim trong util/diagram/node/package-lock.json, D82).
# Chạy một lần sau khi clone: source env.sh && bash util/diagram/setup.sh
set -euo pipefail
cd "$(dirname "$0")/node"
command -v node >/dev/null || { echo "thiếu node (cài Node 22 bằng nvm)"; exit 1; }
npm ci --no-audit --no-fund
node -e "console.log('elkjs', require('elkjs/package.json').version)"
