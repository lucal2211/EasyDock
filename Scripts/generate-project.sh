#!/bin/bash
# Regenerates EasyDock.xcodeproj after adding or removing source files. Usage: Scripts/generate-project.sh [version]
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="${1:-$(grep -o 'MARKETING_VERSION = "[0-9.]*"' EasyDock.xcodeproj/project.pbxproj | head -1 | cut -d'"' -f2)}"
python3 Scripts/generate-project.py . EasyDock de.luca.easydock "$VERSION" 26.0 "$(cat Scripts/project-options.json)"
