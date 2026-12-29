// Draws every platform's icon from the web game's live 3D logo. Needs ImageMagick and Playwright.
//   (in web/: npx wrangler dev)   NODE_PATH=$(npm root -g) node tools/icons.mjs [http://127.0.0.1:8787]
import { createRequire } from "node:module";
import { execFileSync } from "node:child_process";
import { mkdirSync, mkdtempSync, readFileSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";

const { chromium } = createRequire(import.meta.url)("playwright");
const base = process.argv[2] || "http://127.0.0.1:8787";
const root = new URL("..", import.meta.url).pathname;
const tmp = mkdtempSync(join(tmpdir(), "icons-"));
const full = join(tmp, "full.png"), clear = join(tmp, "clear.png");

const browser = await chromium.launch({ args: ["--use-angle=swiftshader", "--enable-unsafe-swiftshader", "--ignore-gpu-blocklist"] });
await Promise.all([[full, "icon", false], [clear, "icon&clear", true]].map(async ([path, q, omitBackground]) => {
  const page = await browser.newPage({ viewport: { width: 1024, height: 1024 } });
  await page.goto(`${base}/?nolag&${q}`, { waitUntil: "load" });
  await page.waitForFunction(() => window.__iconReady, null, { timeout: 90000 });
  await page.waitForTimeout(9000);
  await page.screenshot({ path, omitBackground });
}));
await browser.close();

const magick = (...a) => execFileSync("convert", a);
const size = (from, px, to) => magick(from, "-resize", `${px}x${px}`, "-strip", join(root, to));
// A rounded tile with a margin, as macOS and Windows draw their icons.
const tile = join(tmp, "tile.png");
magick(full, "(", "-size", "1024x1024", "xc:none", "-fill", "white", "-draw", "roundrectangle 0,0 1023,1023 230,230", ")", "-alpha", "off", "-compose", "CopyOpacity", "-composite", tile);
const mac = join(tmp, "mac.png");
magick(tile, "-resize", "824x824", "-background", "none", "-gravity", "center", "-extent", "1024x1024", mac);

const ios = "ios/Runner/Assets.xcassets/AppIcon.appiconset";
for (const i of JSON.parse(readFileSync(join(root, ios, "Contents.json"))).images) {
  magick(full, "-resize", `${parseFloat(i.size) * parseInt(i.scale)}x`, "-alpha", "off", "-strip", join(root, ios, i.filename));
}
for (const px of [16, 32, 64, 128, 256, 512, 1024]) size(mac, px, `macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_${px}.png`);
magick(tile, "-define", "icon:auto-resize=256,128,64,48,32,16", join(root, "windows/runner/resources/app_icon.ico"));
size(tile, 256, "linux/runner/icon.png");

const res = "android/app/src/main/res";
for (const [name, k] of [["mdpi", 1], ["hdpi", 1.5], ["xhdpi", 2], ["xxhdpi", 3], ["xxxhdpi", 4]]) {
  size(tile, 48 * k, `${res}/mipmap-${name}/ic_launcher.png`);
  const px = 108 * k;
  magick(clear, "-resize", `${Math.round(px * 0.68)}x`, "-background", "none", "-gravity", "center", "-extent", `${px}x${px}`, "-strip", join(root, res, `mipmap-${name}/ic_launcher_foreground.png`));
}
mkdirSync(join(root, res, "mipmap-anydpi-v26"), { recursive: true });
writeFileSync(join(root, res, "mipmap-anydpi-v26/ic_launcher.xml"), `<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/icon_ground"/>
    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>
</adaptive-icon>
`);
size(full, 32, "web/favicon.png");
for (const px of [192, 512]) {
  size(tile, px, `web/icons/Icon-${px}.png`);
  size(full, px, `web/icons/Icon-maskable-${px}.png`);
}
console.log("icons drawn");
