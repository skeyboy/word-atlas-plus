#!/usr/bin/env bash
# 验证「删除 app 后重装，进度/设置能否从用户根目录隐藏快照自动恢复」。
#
# 用法：在项目根目录执行
#   bash scripts/verify_recovery.sh
#
# 会临时用 flutter test 跑 scripts/verify_recovery_test.dart：
# 模拟写入 → 清空本地数据（卸载）→ 重装冷启动 → 断言恢复。

set -euo pipefail

# 固定 Flutter 版本 PATH（与其他脚本/文档一致）。
if [ -x /Users/lee/fvm/versions/3.47.8/bin/flutter ]; then
  export PATH="/Users/lee/fvm/versions/3.47.8/bin:$PATH"
fi

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

echo "== 跨卸载进度恢复验证 =="
flutter test scripts/verify_recovery_test.dart
echo "== 验证结束 =="
