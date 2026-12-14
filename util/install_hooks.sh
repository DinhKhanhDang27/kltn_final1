#!/usr/bin/env bash
# Cài git hook của dự án (P0.9): trỏ core.hooksPath tới util/hooks (không chép file, luôn dùng bản mới nhất).
set -euo pipefail
cd "$(dirname "$0")/.."
chmod +x util/hooks/*
git config core.hooksPath util/hooks
echo "Đã cài hook: core.hooksPath = util/hooks ($(ls util/hooks | tr '\n' ' '))"
