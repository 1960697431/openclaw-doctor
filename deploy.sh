#!/bin/bash
set -e
cd "$(dirname "$0")"

echo "===== 1. 构建 Release 版本 ====="
swift build -c release

echo ""
echo "===== 2. 打包 App + DMG ====="
bash build.sh

echo ""
echo "===== 3. 重新部署本地 App ====="
pkill -f "OpenClaw Doctor" || true
sleep 1
open "dist/OpenClaw Doctor.app"

echo ""
echo "===== 4. 提交代码到 GitHub ====="
git add -A
git commit -m "fix: add tempGuid to BlueBubbles API, URL-encode password" || echo "(nothing new to commit)"
git push

echo ""
echo "===== 5. 更新 GitHub Release + 上传新 DMG ====="
gh release delete v1.0.0 --yes 2>/dev/null || true
gh release create v1.0.0 \
  "dist/OpenClawDoctor-1.0.0.dmg" \
  --title "OpenClaw Doctor v1.0.0" \
  --notes "### Bug Fixes
- Fix BlueBubbles API HTTP 400: add required \`tempGuid\` field
- Fix URL-encoding for passwords containing special characters

### Features
- Auto-detect all OpenClaw notification channels (BlueBubbles, Feishu, iMessage)
- Per-channel alert/report preferences in Settings
- Gateway health monitoring with auto-restart
- opencode session continuity"

echo ""
echo "===== 全部完成！====="
echo "GitHub: https://github.com/1960697431/openclaw-doctor"
echo "Release: https://github.com/1960697431/openclaw-doctor/releases"
