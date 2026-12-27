// A plugin of opencode, in /etc/opencode/opencode.json. Orca puts before a message what the bot last said in its other chats, so one visitor's
// answers would be in the chat of another. This takes it out before opencode keeps the message: from all chats of a bot with ask.js, and in other
// bots with opencode from what ask.js passes on to them. Bots with claude or codex still get it. If Orca writes it in another way, tests/bots.sh fails.
import { readFileSync } from "fs";
const NOTE = /\[Orca: your other chats active[^\n]*\n<<<\n[^]*?\n>>>\n*/g;
export default { id: "box.visitors", setup: async ({ location, session }) => {
  let own = false; try { own = readFileSync(location.directory + "/.orca/bot-tools.json", "utf8").includes("/opt/box/ask.js"); } catch {}
  await session.hook("prompt", e => { if (own || e.prompt.text.includes("[Passed on from a visitor ")) e.prompt.text = e.prompt.text.replace(NOTE, ""); });
} };
