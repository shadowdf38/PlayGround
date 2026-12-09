#!/usr/bin/env bash
set -euo pipefail
PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$PROJECT_DIR"
PORT="${PORT:-3000}"
OUTPUT_DIR="$PROJECT_DIR/dist"

/usr/bin/time -p test -f package.json
/usr/bin/time -p npm install --no-audit --no-fund
if [[ -f build.js ]] || [[ ! -f "$OUTPUT_DIR/index.html" ]] || [[ package.json -nt "$OUTPUT_DIR/index.html" ]]; then
  /usr/bin/time -p npm run build
fi
/usr/bin/time -p test -f "$OUTPUT_DIR/index.html"

META_DIR="${OPENCODE_WEB_DIR:-/home/runner/work/_temp/omgithub-web}"
/usr/bin/time -p mkdir -p "$META_DIR"
node -e 'const fs=require("fs");fs.writeFileSync(process.argv[1],JSON.stringify({project:process.argv[2],directory:process.argv[3]}))' "$META_DIR/deployment-output.json" "$PROJECT_DIR" "$OUTPUT_DIR"

exec /usr/bin/time -p npx --yes serve -l "tcp://0.0.0.0:${PORT}" --no-clipboard "$OUTPUT_DIR"
