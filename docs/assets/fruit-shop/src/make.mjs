// Makes the GIFs and the still pictures of this folder from story.js and words.js. Needs node 22 or newer, Chrome and ffmpeg; botbox itself needs none of this.
//   node make.mjs                 all files, into the folder above
//   node make.mjs frames <folder>  only single pictures, one for each second, to look at
// CHROME=<program> chooses another Chrome or Chromium.
import { spawn } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync, writeFileSync, mkdirSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url)), FPS = 12.5;      // a GIF counts in hundredths of a second, so 8 for each picture
const chrome = process.env.CHROME || (process.platform === "darwin" ? "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" : "google-chrome");
const code = readFileSync(join(here, "words.js"), "utf8") + readFileSync(join(here, "story.js"), "utf8");
const { LENGTH } = new Function(code + "; return { LENGTH };")();

async function browser(work) {      // work(picture): picture(<JavaScript that gives an SVG>, width, height, scale) is a PNG
  const home = mkdtempSync(join(tmpdir(), "story-"));
  const p = spawn(chrome, ["--headless=new", "--remote-debugging-port=0", `--user-data-dir=${home}`, "--no-first-run", "--hide-scrollbars", "--window-size=2000,1700", "--force-color-profile=srgb", "about:blank"], { stdio: ["ignore", "ignore", "pipe"] });
  const gone = new Promise(r => p.once("close", r));
  try {
    const url = await new Promise((resolve, reject) => { let s = ""; p.on("error", reject); p.on("close", () => reject(new Error("Chrome ended: " + s))); p.stderr.on("data", d => { const m = (s += d).match(/ws:\/\/\S+/); if (m) resolve(m[0]); }); });
    const ws = new WebSocket(url), wait = new Map(); let n = 0; await new Promise((resolve, reject) => { ws.onopen = resolve; ws.onerror = reject; });
    ws.onmessage = e => { const m = JSON.parse(e.data), w = wait.get(m.id); if (w) { wait.delete(m.id); m.error ? w[1](new Error(m.error.message)) : w[0](m.result); } };
    let sessionId; const ask = (method, params = {}) => new Promise((resolve, reject) => { wait.set(++n, [resolve, reject]); ws.send(JSON.stringify({ id: n, method, params, sessionId })); });
    const { targetId } = await ask("Target.createTarget", { url: "about:blank" }); ({ sessionId } = await ask("Target.attachToTarget", { targetId, flatten: true }));
    const run = async expression => { const r = await ask("Runtime.evaluate", { expression }); if (r.exceptionDetails) throw new Error(r.exceptionDetails.exception?.description || r.exceptionDetails.text); };
    await run(code.replace(/^const /gm, "var ") + '; document.body.style.margin = 0; document.body.innerHTML = "<div></div>";');
    // The window is bigger than any picture (--window-size), and pictures are of all of what is shown, not of a part: otherwise Chrome now and then repeats a piece of it.
    let size; await work(async (svg, width, height, scale = 1) => {
      if (size !== width + "x" + height) { size = width + "x" + height; await ask("Emulation.setDeviceMetricsOverride", { width, height, deviceScaleFactor: scale, mobile: false }); }
      await run(`document.body.firstChild.innerHTML = ${svg}`);
      return Buffer.from((await ask("Page.captureScreenshot")).data, "base64"); });
    ws.close();
  } finally { p.kill(); await gone; rmSync(home, { recursive: true, force: true, maxRetries: 5 }); }
}

async function gif(lang, file) {
  const f = spawn("ffmpeg", ["-v", "error", "-y", "-f", "image2pipe", "-c:v", "png", "-framerate", String(FPS), "-i", "-",
    "-vf", "split[a][b];[a]palettegen=max_colors=160:stats_mode=full[p];[b][p]paletteuse=dither=none:diff_mode=rectangle", "-loop", "0", file], { stdio: ["pipe", "inherit", "inherit"] });
  const done = new Promise((resolve, reject) => { f.on("error", reject); f.on("close", c => c ? reject(new Error("ffmpeg ended with " + c)) : resolve()); });
  await browser(async picture => { for (let i = 0; i < Math.round(LENGTH * FPS); i++) if (!f.stdin.write(await picture(`draw(${i / FPS}, WORDS["${lang}"])`, 960, 540))) await new Promise(r => f.stdin.once("drain", r)); });
  f.stdin.end(); await done;
}

const [mode, folder] = process.argv.slice(2), langs = [["en", ""], ["zh-CN", ".zh-CN"]];
if (mode === "frames") mkdirSync(folder, { recursive: true });
await Promise.all(langs.flatMap(([lang, end]) => mode === "frames"
  ? [browser(async picture => { for (let t = 0.5; t < LENGTH; t++) writeFileSync(join(folder, `${lang}-${String(Math.floor(t)).padStart(2, "0")}.png`), await picture(`draw(${t}, WORDS["${lang}"])`, 960, 540)); })]
  : [gif(lang, join(here, "..", `story${end}.gif`)), browser(async picture => writeFileSync(join(here, "..", `overview${end}.png`), await picture(`overview(WORDS["${lang}"])`, 960, 772, 2)))]));
