#!/usr/bin/env bash
# Turns the logo drawings in this folder into the pictures the app loads:
# assets/logos/<mascot>.webp, 512 x 512, transparent. Each drawing is trimmed to
# what it actually paints and centred, so every logo fills the same space.
# Needs Git Bash and Microsoft Edge. Run from anywhere:
#   bash logo-redraws/build-logos.sh
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
out="$here/../assets/logos"
work="$(mktemp -d)"
trap 'rm -rf "$work" 2>/dev/null || true' EXIT
mkdir -p "$out"

page="$work/convert.html"
{
  echo '<!doctype html><meta charset="utf-8"><pre id="out"></pre>'
  for svg in "$here"/*.svg; do
    name="$(basename "$svg" .svg)"
    printf '<script type="text/plain" data-name="%s">' "$name"
    cat "$svg"
    echo '</script>'
  done
  cat <<'JS'
<script>
(async () => {
  const log = document.getElementById('out');
  const canvas = (w, h) => Object.assign(document.createElement('canvas'), { width: w, height: h });
  for (const el of document.querySelectorAll('script[data-name]')) {
    const name = el.dataset.name;
    try {
      let svg = el.textContent.trim();
      const box = svg.match(/viewBox="([^"]+)"/);
      const [x, y, w, h] = box[1].trim().split(/\s+/).map(Number);
      // Room around the drawing, so nothing at its edge is cut off.
      const pad = 48, W = w + 2 * pad, H = h + 2 * pad, k = 1200 / Math.max(W, H);
      svg = svg.replace(box[0], `viewBox="${x - pad} ${y - pad} ${W} ${H}"`)
               .replace(/\swidth="[\d.]+"\s+height="[\d.]+"/, ` width="${Math.round(W * k)}" height="${Math.round(H * k)}"`);
      const img = new Image();
      img.src = 'data:image/svg+xml;charset=utf-8,' + encodeURIComponent(svg);
      await img.decode();
      const big = canvas(img.width, img.height), b = big.getContext('2d');
      b.drawImage(img, 0, 0);
      const data = b.getImageData(0, 0, big.width, big.height).data;
      let left = big.width, top = big.height, right = -1, bottom = -1;
      for (let py = 0; py < big.height; py++) {
        for (let px = 0; px < big.width; px++) {
          if (data[(py * big.width + px) * 4 + 3] > 8) {
            if (px < left) left = px;
            if (px > right) right = px;
            if (py < top) top = py;
            if (py > bottom) bottom = py;
          }
        }
      }
      const cut = left <= 0 || top <= 0 || right >= big.width - 1 || bottom >= big.height - 1;
      const cw = right - left + 1, ch = bottom - top + 1, s = 500 / Math.max(cw, ch);
      const small = canvas(512, 512), c = small.getContext('2d');
      c.imageSmoothingQuality = 'high';
      c.drawImage(big, left, top, cw, ch, (512 - cw * s) / 2, (512 - ch * s) / 2, cw * s, ch * s);
      log.textContent += `LOGO|${name}|${cut ? 'CUT' : 'whole'}|${cw}x${ch}|${small.toDataURL('image/webp', 0.95).split(',')[1]}\n`;
    } catch (e) {
      log.textContent += `LOGO|${name}|FAILED|${e}|\n`;
    }
  }
  log.textContent += 'DONE\n';
})();
</script>
JS
} > "$page"

edge="/c/Program Files (x86)/Microsoft/Edge/Application/msedge.exe"
[ -f "$edge" ] || edge="/c/Program Files/Microsoft/Edge/Application/msedge.exe"
timeout 180 "$edge" --headless=new --disable-gpu --no-first-run \
  "--user-data-dir=$(cygpath -w "$work/profile")" --virtual-time-budget=120000 \
  --dump-dom "file:///$(cygpath -m "$page")" > "$work/dom.txt" 2>/dev/null || true

grep -q 'DONE' "$work/dom.txt" || { echo "the conversion did not finish" >&2; exit 1; }
count=0; problems=0
while IFS='|' read -r _ name state size data; do
  if [ "$state" != "whole" ]; then
    echo "problem: $name $state $size"; problems=$((problems + 1)); continue
  fi
  printf '%s' "$data" | tr -d '\r' | base64 -d > "$out/$name.webp"
  count=$((count + 1))
done < <(grep -o 'LOGO|[a-z]*|[^<]*' "$work/dom.txt")
echo "wrote $count logos to assets/logos, $problems with problems"
[ "$problems" -eq 0 ]
