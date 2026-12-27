#!/usr/local/bin/node
// The only two tools of a bot that talks to strangers, such as the template waiter: see the other bots, and ask one of them. Orca starts it
// with every chat of the bot (.orca/bot-tools.json in the bot's folder), and the bot's opencode.json forbids all other tools.
// No shell, and the bot chooses only a name from the list and the text, so what a visitor says never becomes a command or an option.
const { execFile } = require("child_process"), fs = require("fs"), me = process.env.ORCA_AGENT_SESSION_ID;      // the chat that this one was started for
const orca = (...args) => new Promise((resolve, reject) => execFile("orca-ide", [...args, "--json"], { timeout: 30000 }, (error, out) => {
  let r; try { r = JSON.parse(out); } catch {} r?.ok ? resolve(r.result) : reject(new Error(r?.error?.message || "Orca gave no answer")); }));
const same = (a, b) => String(a).trim().toLowerCase() === String(b).trim().toLowerCase();
const others = async () => {      // may-ask.txt in the bot's folder is the owner's: names, one in each line; without a name in it, all bots
  let only = ""; try { only = fs.readFileSync("may-ask.txt", "utf8"); } catch (e) { if (e.code !== "ENOENT") throw new Error("may-ask.txt cannot be read, so no bot can be asked."); }
  only = only.split("\n").map(l => l.replace(/#.*/, "").trim()).filter(Boolean);
  return (await orca("bot", "list")).bots.filter(b => !b.self && !b.paused && (!only.length || only.some(n => same(n, b.name))));
};

const tools = {
  list_bots: { description: "List the other bots of your owner, and what each of them knows.", inputSchema: { type: "object", properties: {} },
    run: async () => (await others()).map(b => `${b.name}: ${b.specialty || "?"}`).join("\n") || "There are no other bots." },
  ask_bot: { description: "Ask one of the bots of list_bots, or pass on to it what the visitor wants done, such as a message, an order or a booking. Its answer arrives later, as a new message to you. End your turn after that; when the answer is there, send the complete answer to the visitor.",
    inputSchema: { type: "object", required: ["bot", "question"], properties: { bot: { type: "string", description: "its name, as in list_bots" }, question: { type: "string", description: "the whole question, message or order, with all that the bot needs to know" } } },
    run: async ({ bot, question }) => {
      const b = (await others()).find(b => same(b.name, bot)), text = String(question).trim().slice(0, 8000);
      if (!b || !text) throw new Error(b ? "The question is empty." : "There is no such bot; see list_bots.");
      // Every conversation has a chat of its own with the asked bot, which begins with this one's address. Not the bot's Home Chat: that has what the owner said.
      const from = new RegExp(`^\\W*From: \\S+ \\(orca_session_id:${me}\\) `), mine = (await orca("bot", "chats", `--bot=${b.id}`)).chats.find(c => !c.home && !c.self && from.test(c.lastAsked));
      await orca("orchestration", "send", `--to=bot:${b.id}`, "--type=question", `--chat=${mine ? mine.id : "new"}`, `--subject=${text.replace(/\s+/g, " ").slice(0, 80)}`,
        `--body=[Passed on from a visitor who is not your owner.]\n\n${text}`);
      return `Asked ${b.name}. The answer comes as a new message.`; } } };

require("readline").createInterface({ input: process.stdin }).on("line", async line => {      // MCP: one JSON object in each line
  const { id, method, params } = JSON.parse(line); if (id === undefined) return;
  const answer = r => console.log(JSON.stringify({ jsonrpc: "2.0", id, ...r })), text = (text, isError) => answer({ result: { content: [{ type: "text", text }], isError } });
  if (method === "initialize") answer({ result: { protocolVersion: params.protocolVersion, capabilities: { tools: {} }, serverInfo: { name: "bots", version: "1" } } });
  else if (method === "ping") answer({ result: {} });
  else if (method === "tools/list") answer({ result: { tools: Object.entries(tools).map(([name, { description, inputSchema }]) => ({ name, description, inputSchema })) } });
  else if (method === "tools/call" && Object.hasOwn(tools, params.name)) tools[params.name].run(params.arguments || {}).then(t => text(t, false), e => text(e.message, true));
  else answer({ error: { code: -32601, message: "unknown" } });
});
