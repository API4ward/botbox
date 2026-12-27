#!/usr/local/bin/node
// Runs as dev. Makes bots from the templates in /opt/box/bots, and in ~/.box/bots after ./box import: one folder for each, with template.json (name, what it is for,
// agent, model) and everything else, such as SOUL.md, for the bot's own folder. "bots.js" at every start: those that a new project still waits for; "bots.js list";
// "bots.js add <template>"; "bots.js check <template...>": a line for each, whether the bot is there and its model too.
// Exit code 3: the agent of the template is not there, because it has no login or Orca was not restarted since.
const fs = require("fs"), path = require("path"), { execFile } = require("child_process"), H = process.env.HOME, o = H + "/.config/orca/";
const S = "/opt/Orca/resources/app.asar.unpacked/out/shared/remote-runtime/", { sendRemoteRuntimeRequestOnSocket: send } = require(S + "requests/remote-runtime-request-socket.js");
const { parsePairingCode } = require(S + "pairing/pairing.js"), { pairedRuntimeConnectionFromOffer } = require(S + "pairing/paired-runtime-connection.js");
const read = f => { try { return fs.readFileSync(f, "utf8"); } catch { return ""; } }, sleep = ms => new Promise(r => setTimeout(r, ms)), same = (a, b) => a.toLowerCase() === b.toLowerCase();
const cli = (...args) => new Promise((resolve, reject) => execFile("orca-ide", [...args, "--json"], { timeout: 20000, maxBuffer: 1e8 }, (error, out) => {
  let r; try { r = JSON.parse(out); } catch {} r?.ok ? resolve(r.result) : reject(new Error(r?.error?.message || error?.message || "Orca gave no answer")); }));
const templates = () => {      // id: the name of its folder; one of the package replaces one of the image
  const all = new Map(); for (const T of ["/opt/box/bots/", H + "/.box/bots/"]) if (fs.existsSync(T)) for (const id of fs.readdirSync(T)) { const dir = T + id, file = dir + "/template.json"; if (fs.existsSync(file)) all.set(id, { name: id, agent: "opencode", ...JSON.parse(read(file)), id, dir }); }
  return [...all.values()]; };

// Orca lets only its owner make a bot, not a program in the project. So this pairs like the owner's phone, and takes that back at once.
// The file has the device's ID until then: after a hard kill the next start or import takes it back.
const DEVICE = o + "box-device", revoke = async () => { const id = read(DEVICE).trim(); if (id) { await cli("pair", "revoke", id).catch(async e => { if ((await cli("pair", "devices")).devices.some(d => d.deviceId === id)) throw e; }); fs.rmSync(DEVICE); } };
async function asOwner(work) {
  await revoke();
  const offer = await cli("pair", "--mobile", "--address", "127.0.0.1:6768"), to = pairedRuntimeConnectionFromOffer(parsePairingCode(offer.pairingUrl)); fs.writeFileSync(DEVICE, offer.deviceId);
  try { return await work(async (method, params) => { const r = await send(to, method, params, 15000); if (!r.ok) throw new Error(r.error?.message || method); return r.result; }); } finally { await revoke(); }
}
for (const s of ["SIGINT", "SIGTERM", "SIGHUP"]) process.on(s, () => revoke().finally(() => process.exit(1)));

// What a new project still waits for: a template in each line, and the ID of its bot from when it exists until it is complete;
// "new:<time>" while Orca makes it: if we end before its answer, the bot is there, and the next start or import completes it. A bot from another time is the owner's.
const WAIT = o + "box-bots", waiting = () => read(WAIT).split("\n").filter(Boolean).map(l => l.split(" "));
const wait = (name, id) => { const l = waiting().filter(w => w[0] !== name); if (id !== undefined) l.push([name, id]); fs.writeFileSync(WAIT, l.map(w => w.join(" ").trim() + "\n").join("")); };
const agents = () => rpc("bots.agentChoices").then(r => r.newChatAgents.map(a => a.agent));
const rpc = (method, params = {}) => new Promise((resolve, reject) => {      // see agents.js
  const { transports, authToken } = JSON.parse(read(o + "orca-runtime.json")); let text = "";
  const s = require("net").connect(transports.find(t => t.kind === "unix").endpoint, () => s.write(JSON.stringify({ id: "box", authToken, method, params }) + "\n"));
  s.setTimeout(15000, () => s.destroy(new Error("no answer"))); s.on("error", reject); s.on("close", () => reject(new Error("closed")));
  s.on("data", part => { text += part; for (const l of text.split("\n").slice(0, -1)) { const r = JSON.parse(l); if (r.id === "box") { r.ok ? resolve(r.result) : reject(new Error(r.error?.message)); s.destroy(); } } });
});

async function offered(agent) {      // the models of an agent
  // The same model has another first part with OpenCode Zen than with Go. opencode itself tells, because after a change between them Orca still gives its old list.
  const list = () => agent !== "opencode" ? cli("agent", "models", "--agent", agent).then(r => r.models.map(m => m.id), () => [])
    : new Promise(r => execFile("opencode", ["models"], { cwd: "/tmp", timeout: 20000 }, (e, out) => r((out || "").split("\n").map(l => l.trim()).filter(l => /^[\w-]+\/\S+$/.test(l)))));
  let models = []; for (let i = 0; !models.length && i < 5; i++) { if (i) await sleep(1000); models = await list(); }
  return models;
}
// What in the tools of a bot keeps all its chats from starting, or "". Orca locks headers with a keyring, which is not here; the same rule is in "missing" of box.
// Only names, because a header can hold a key.
function broken(folder) {
  const file = `${H}/.orca/bots/${folder}/.orca/bot-tools.json`; if (!fs.existsSync(file)) return "";
  let bad; try { bad = JSON.parse(read(file)).servers.filter(s => "url" in s && s.headers && typeof s.headers === "object" && Object.keys(s.headers).length); } catch { return `${file} is not JSON with a list of servers, and then no chat of the bot starts`; }
  const names = bad.map(s => JSON.stringify(typeof s.name === "string" ? s.name.slice(0, 64) : "(no name)")).join(", ");
  return names && `these tools in ${file} have headers: ${names}. Orca cannot lock headers in a project, and then no chat of the bot starts. Let a program add them; see Tools with headers in docs/format.md`;
}
async function add(t) {
  const half = waiting().find(w => w[0] === t.id)?.[1]; let bot = (await rpc("bots.list")).bots.find(b => same(b.name, t.name));
  const after = half?.startsWith("new:") ? bot?.createdAt - half.slice(4) : -1;
  if (bot && bot.id !== half && !(after >= 0 && after < 60000)) { wait(t.id); return "exists"; }
  const models = t.model ? await offered(t.agent) : [];
  const model = t.model && models.find(m => m === t.model || m.endsWith("/" + t.model));
  await asOwner(async call => {
    // takingOver: without Orca's first message to a new bot, which asks it to introduce itself.
    if (!bot) wait(t.id, "new:" + Date.now());
    bot = bot || (await call("bots.create", { name: t.name, agent: t.agent, takingOver: true, ...(model && { launch: { model } }) })).bot; wait(t.id, bot.id);
    bot = (await call("bots.list")).bots.find(b => b.id === bot.id);
    fs.cpSync(t.dir, `${H}/.orca/bots/${bot.folder}`, { recursive: true, filter: f => f !== t.dir + "/template.json" });
    // codex starts its tools without the environment, so they would not have the values of the project.
    const tools = `${H}/.orca/bots/${bot.folder}/.orca/bot-tools.json`;
    if (t.agent === "codex" && fs.existsSync(tools)) { const all = JSON.parse(read(tools)); for (const s of all.servers || []) if (s.command) Object.assign(s, { command: "/opt/box/with-env", args: [s.command, ...s.args || []] }); fs.writeFileSync(tools, JSON.stringify(all, null, 2) + "\n"); }
    await call("bots.update", { botId: bot.id, updates: { lookAround: { on: false }, tidyUp: { on: false } } });
  });
  wait(t.id); return model || (t.model ? `the default of ${t.agent}, because ${t.model} is not offered` : `the default of ${t.agent}`);
}

(async () => {
  const [cmd, ...ids] = process.argv.slice(2), [name] = ids, all = templates();
  if (!cmd) {
    if (!waiting().length && !fs.existsSync(DEVICE)) return;
    const mine = all.filter(t => waiting().some(w => w[0] === t.id) && (process.env.LOGINS || "").split(" ").includes(t.agent));      // the others wait for a login
    for (let left = 120, last; ; left--) {
      if (!left) return console.error("box: the bots of a new project are not complete, the next start tries again:", last.message);
      try { await revoke(); for (const t of mine) if (waiting().some(w => w[0] === t.id)) { if (!(await agents()).includes(t.agent)) throw new Error(`Orca does not offer ${t.agent} yet`); await add(t); } return; } catch (e) { last = e; await sleep(1000); }
    }
  }
  if (cmd === "check") {
    const { bots } = await rpc("bots.list"), models = {};
    for (const id of ids) {
      const t = all.find(t => t.id === id), bot = t && bots.find(b => same(b.name, t.name)), model = bot?.launch?.model, agent = bot?.agent || t?.agent, tools = bot && broken(bot.folder);
      if (tools) console.log(`FAILED\tbot ${t.name}: ${tools}`);
      if (model) models[agent] ||= await offered(agent);
      const line = !t ? `FAILED\tbot ${id}: its template is gone` : !bot ? `FAILED\tbot ${t.name} is not there; make it with: ./box bot ${require("os").hostname()} ${id}`
        : model && !models[agent].includes(model) ? `FAILED\tbot ${t.name}: the login of ${agent} has no model ${model}; choose another one for this bot in Orca`
        : !model && t.model ? `FAILED\tbot ${t.name}: the login of ${agent} has no model ${t.model}; choose one for this bot in Orca`
        : `ok\tbot ${t.name}, model: ${model || "the default of " + agent}`;
      if (!tools || !line.startsWith("ok")) console.log(line);
    }
    return;
  }
  const have = (await cli("bot", "list")).bots.map(b => b.name), can = await agents(), missing = all.filter(t => !have.some(n => same(n, t.name)) && !can.includes(t.agent));
  if (cmd === "list") {
    for (const t of all) console.log(`${t.id}${t.id === t.name ? "" : ` (${t.name})`}\t${have.some(n => same(n, t.name)) ? "imported" : missing.includes(t) ? "needs " + t.agent : "available"}\t${t.for || ""}`);
    if (missing.length) { console.error(missing[0].agent); process.exitCode = 3; }
    return;
  }
  const t = all.find(t => t.id === name); if (!t) { console.error(`no template ${name}; there are: ${all.map(t => t.id).join(", ")}`); process.exitCode = 1; return; }
  if (missing.includes(t)) { console.error(t.agent); process.exitCode = 3; return; }
  const r = await add(t); console.log(r === "exists" ? `there is already a bot ${t.name}; nothing was changed` : `imported ${t.name}, model: ${r}`);
})().catch(e => { console.error(e.message); process.exitCode = 1; }).finally(() => process.exit());
