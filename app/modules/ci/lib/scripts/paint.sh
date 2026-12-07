# The Paint check: the committed graphics exports (gfx/*, the TIC-80 cart
# sections, assets/*.png) must be what WarpEngine Paint writes from the
# .aseprite sources, and the project's we.*.json files must match their schemas
# (warpengine-paint validate, when the CLI has it). Inputs: PAINT_CLI (the URL of warpengine-paint.cjs) and
# UPDATE_SERVER (the host whose graphics profiles the check reads).
if [ -z "$(find . -path ./node_modules -prune -o -path ./.git -prune -o \( -name '*.aseprite' -o -name '*.ase' \) -print | head -n 1)" ]; then
  echo "no .aseprite sources: Paint check skipped"
  exit 0
fi
node -e 'fetch(process.argv[1]).then((r) => { if (!r.ok) throw new Error(r.status + " " + process.argv[1]); return r.arrayBuffer() }).then((b) => require("fs").writeFileSync("/tmp/warpengine-paint.cjs", Buffer.from(b)))' "$PAINT_CLI"
if node /tmp/warpengine-paint.cjs --help 2>&1 | grep -q 'warpengine-paint validate'; then
  node /tmp/warpengine-paint.cjs validate --host "$UPDATE_SERVER"
fi
node /tmp/warpengine-paint.cjs check --host "$UPDATE_SERVER"
