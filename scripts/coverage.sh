#!/bin/bash
# ShotKit 覆盖率收集与门槛检查。
# 门槛作用于「算法层」（Core/Vision/Director，单测真正保护的部分）；
# UI 层（SwiftUI View/AVFoundation 胶水）只报告不设门槛，由 UI 测试与真机验收保护。
# 用法: scripts/coverage.sh [算法层门槛百分比，默认 80]
set -euo pipefail
cd "$(dirname "$0")/.."

THRESHOLD="${1:-80}"
DERIVED="build/DerivedData"
DEST='platform=iOS Simulator,name=iPhone 18 Pro'

xcodebuild -project ShotKit.xcodeproj -scheme ShotKit \
  -destination "$DEST" \
  -derivedDataPath "$DERIVED" \
  -enableCodeCoverage YES \
  test CODE_SIGNING_ALLOWED=NO > build/coverage.log 2>&1

XCRESULT=$(ls -td "$DERIVED"/Logs/Test/*.xcresult | head -1)
xcrun xccov view --report --only-targets --json "$XCRESULT" > build/coverage.json
xcrun xccov view --report --files-for-target ShotKit.app --json "$XCRESULT" > build/coverage_files.json

SHOTKIT_COVERAGE_THRESHOLD="$THRESHOLD" python3 - <<'EOF'
import json, os, sys

targets = json.load(open('build/coverage.json'))
app = [t for t in targets if t.get('name') == 'ShotKit.app']
if app:
    covered = app[0].get('coveredLines', 0)
    total = app[0].get('executableLines', 0)
    if total:
        print(f'全 app 行覆盖率: {covered/total*100:.1f}% ({covered}/{total})')

file_data = json.load(open('build/coverage_files.json'))
files = file_data[0].get('files', []) if file_data else []
algorithm = [f for f in files
             if '/Core/' in f.get('path', '')
             or '/Vision/' in f.get('path', '')
             or '/Director/' in f.get('path', '')]
covered = sum(f.get('coveredLines', 0) for f in algorithm)
total = sum(f.get('executableLines', 0) for f in algorithm)
pct = covered / total * 100 if total else 0
print(f'算法层行覆盖率: {pct:.1f}% ({covered}/{total})')

threshold = int(os.environ.get('SHOTKIT_COVERAGE_THRESHOLD', '80'))
if pct < threshold:
    print(f'算法层低于 {threshold}% 门槛')
    sys.exit(1)
EOF
