#!/usr/local/bin/node
// Runs as dev at every start: Orca offers claude, codex and opencode if they have a login. Only a change since the last start counts,
// so what the owner chose in Orca stays. Before there was opencode, the first two were always on.
// It asks the running Orca, because Orca does not start any more if another program has changed its files.
const fs = require("fs"), net = require("net"), o = process.env.HOME + "/.config/orca/", tools = ["claude", "codex", "opencode"];
const has = text => tools.filter(t => text.trim().split(/\s+/).includes(t));
let old = "claude codex"; try { old = fs.readFileSync(o + "box-logins", "utf8"); } catch {}
const was = has(old), now = has(process.env.LOGINS || "");
const on = now.filter(t => !was.includes(t)), off = was.filter(t => !now.includes(t));

const ask = (method, params) => new Promise((resolve, reject) => {      // as orca-ide itself does it
  const { transports, authToken } = JSON.parse(fs.readFileSync(o + "orca-runtime.json", "utf8")); let text = "";
  const s = net.connect(transports.find(t => t.kind === "unix").endpoint, () => s.write(JSON.stringify({ id: "box", authToken, method, params }) + "\n"));
  s.setTimeout(5000, () => s.destroy(new Error("no answer"))); s.on("error", reject); s.on("close", () => reject(new Error("closed")));
  s.on("data", part => { text += part; for (const line of text.split("\n").slice(0, -1)) { const r = JSON.parse(line); if (r.id === "box") { r.ok ? resolve(r.result.settings) : reject(new Error(line.slice(0, 300))); s.destroy(); } } });
});

(async () => {
  if (!now.length || !on.length && !off.length) return;      // without any login at all everything stays
  for (let left = 120, last; ; left--) {
    if (!left) { console.error("box: Orca still offers the agents as before:", last.message); return; }
    try {
      const { disabledTuiAgents: disabled = [], defaultTuiAgent } = await ask("settings.get", {});
      await ask("settings.update", { disabledTuiAgents: [...disabled.filter(t => !on.includes(t) && !off.includes(t)), ...off],
        ...(off.includes(defaultTuiAgent) && { defaultTuiAgent: ["claude", "opencode", "codex"].find(t => now.includes(t)) }) });
      return fs.writeFileSync(o + "box-logins", now.join(" ") + "\n");
    } catch (e) { last = e; await new Promise(r => setTimeout(r, 500)); }
  }
})();
