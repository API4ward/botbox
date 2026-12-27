// The drawing of the fruit-shop story. draw(time, words) returns one picture as SVG, overview(words) the still one.
// All words are in words.js, and the order and length of the acts are in ACTS. make.mjs turns this into the files.
const ACTS = [["create", 4.4], ["pack", 6.2], ["import", 7.8], ["run", 5], ["message", 11.4]];
const LENGTH = ACTS.reduce((sum, [, s]) => sum + s, 0), W = 960, H = 540;

const STYLE = `text{font-family:system-ui,-apple-system,"Segoe UI","PingFang SC","Microsoft YaHei","Noto Sans CJK SC",sans-serif;fill:#1f2328;text-anchor:middle;font-size:18px}
.h{font-size:27px;font-weight:650}.t{font-weight:600}.s{fill:#59636e;font-size:17px}.m{font-family:ui-monospace,Menlo,Consolas,"PingFang SC","Microsoft YaHei",monospace;font-size:17px;font-weight:600}.l{text-anchor:start}.b{font-size:20px;font-weight:600}
.card{fill:#fff;stroke:#c3cad2;stroke-width:1.5}.box{fill:#fff6e0;stroke:#d4a72c;stroke-width:2}.proj{fill:#eaf5ff;stroke:#218bff;stroke-width:2;stroke-dasharray:7 5}.bot{fill:#ddf4e4;stroke:#2da44e;stroke-width:1.5}.key{fill:#f6edff;stroke:#a475f9;stroke-width:1.5}
.warn{fill:#fff1f0;stroke:#e5534b;stroke-width:1.5}.a{fill:none;stroke:#59636e;stroke-width:2;marker-end:url(#e)}.w{fill:none;stroke:#2da44e;stroke-width:2.5}.p{fill:none;stroke:#a475f9;stroke-width:2.5}.f{fill:none;stroke:#aeb6bf;stroke-width:2}`;

const clamp = x => Math.max(0, Math.min(1, x)), ease = x => { x = clamp(x); return x * x * (3 - 2 * x); };
const show = (now, from, what) => { const o = ease((now - from) / 0.4); return o ? `<g opacity="${o.toFixed(2)}">${what}</g>` : ""; };      // appears at second "from"
const escape = s => String(s).replace(/&/g, "&amp;").replace(/</g, "&lt;");
const text = (x, y, s, c = "") => `<text x="${x}" y="${y}" class="${c}">${escape(s)}</text>`;
const card = (x, y, w, h, c = "card") => `<rect x="${x}" y="${y}" width="${w}" height="${h}" rx="10" class="${c}"/>`;
const bot = (x, y, name, hot) => `<circle cx="${x}" cy="${y}" r="42" class="bot"${hot ? ' style="stroke-width:4"' : ""}/>` + text(x, y + 6, name, "t");
const label = (x, y, w, h, title, small, c, hot) => `<g${hot ? ' style="stroke-width:4"' : ""}>${card(x, y, w, h, c)}</g>` + text(x + w / 2, y + (small ? h / 2 - 5 : h / 2 + 6), title, "t") + (small ? text(x + w / 2, y + h / 2 + 18, small, "s") : "");
const line = (points, c) => `<path d="M${points.map(p => p.join(" ")).join("L")}" class="${c}"/>`;
const along = (points, part) => {      // the place after a part (0 to 1) of the way
  const sizes = points.slice(1).map((p, i) => Math.hypot(p[0] - points[i][0], p[1] - points[i][1])); let left = ease(part) * sizes.reduce((a, b) => a + b, 0);
  for (let i = 0; i < sizes.length; i++) { if (left <= sizes[i] || i === sizes.length - 1) { const k = left / sizes[i]; return [points[i][0] + (points[i + 1][0] - points[i][0]) * k, points[i][1] + (points[i + 1][1] - points[i][1]) * k]; } left -= sizes[i]; } };
const letter = ([x, y], n, fill = "#d4a72c") => `<g transform="translate(${x.toFixed(1)} ${y.toFixed(1)})"><rect x="-21" y="-15" width="42" height="30" rx="5" fill="${fill}" stroke="#fff" stroke-width="2"/>` +
  (n ? `<text y="6" style="fill:#fff;font-weight:700">${n}</text>` : `<path d="M-16 -10L0 3L16 -10" fill="none" stroke="#fff" stroke-width="2.5"/>`) + "</g>";
const boxFile = (x, y, w, h, name) => `<path d="M${x + 10} ${y}H${x + w - 28}L${x + w} ${y + 28}V${y + h - 10}a10 10 0 0 1-10 10H${x + 10}a10 10 0 0 1-10-10V${y + 10}a10 10 0 0 1 10-10Z" class="box"/>` + (name ? text(x + w / 2, y + 32, name, "m") : "");
const tick = (x, y) => `<circle cx="${x}" cy="${y}" r="12" fill="#2da44e"/><path d="M${x - 5} ${y}l4 4l7-8" fill="none" stroke="#fff" stroke-width="2.5"/>`;
const caption = (one, two) => text(W / 2, 480, one, "b") + (two ? text(W / 2, 511, two, "s") : "");

const scenes = {
  create(t, w) {
    return card(40, 116, 560, 316) + text(320, 148, w.inOrca, "t") +
      show(t, 0.3, bot(170, 232, "waiter") + text(170, 304, w.waiterJob, "s") + card(95, 326, 150, 36) + text(170, 350, "SOUL.md", "m")) +
      show(t, 1.1, line([[214, 232], [418, 232]], "a") + text(316, 220, w.asks, "s") + bot(466, 232, "fruit") + text(466, 304, w.fruitJob, "s") + card(376, 326, 180, 36) + text(466, 350, "SOUL.md", "m") + card(376, 372, 180, 36) + text(466, 396, "skills/prices", "m")) +
      show(t, 2, line([[510, 232], [668, 232]], "a") + card(676, 116, 244, 316) + text(798, 148, w.code, "t") + label(696, 200, 204, 64, "shop-api", w.service, "card") + text(798, 304, w.codeFiles, "s") + card(716, 326, 164, 36) + text(798, 350, "server.py", "m") + card(716, 372, 164, 36) + text(798, 396, "prices.csv", "m")) +
      caption(w.createOne, w.createTwo);
  },
  pack(t, w) {
    const parts = [["box.json", w.partList], ["bots/fruit", w.partBots], ["code/shop-api", w.partCode], ["Dockerfile", w.partDocker], ["init, start, check", w.partScripts]];
    const fly = i => ease((t - 1.9 - i * 0.22) / 0.55), done = ease((t - 3.4) / 0.4), words = 1 - ease((t - 1.5) / 0.3);
    return boxFile(560, 100, 320, 338, "fruit-shop.box") +
      parts.map(([name, what], i) => { const k = fly(i), x = 60 + 520 * k, y = 146 + i * 50; return card(x, y, 280, 44) + text(x + 140, y + 28, name, "m") + (words ? `<g opacity="${words.toFixed(2)}">${text(352, y + 28, what, "s l")}</g>` : ""); }).join("") +
      (done ? `<g opacity="${done}">` + card(60, 130, 400, 116, "key") + text(260, 164, w.notIn, "t") + text(260, 192, w.notInWhat, "s") + text(260, 220, "needs: SHOP_PASSWORD", "m") +
        card(60, 272, 400, 128) + text(260, 304, w.twoWays, "t") + text(260, 336, w.byHand, "s") + text(260, 368, w.byPlugin, "s") + "</g>" : "") +
      caption(w.packOne, w.packTwo);
  },
  import(t, w) {
    const filled = t > 2.7, steps = w.steps, at = i => 3.3 + i * 0.5;
    return boxFile(40, 112, 270, 88) + text(175, 150, "fruit-shop.box", "m") + text(175, 178, "needs: SHOP_PASSWORD", "s") +
      card(40, 226, 270, 78) + text(175, 254, "env.yaml", "m") + text(175, 284, "SHOP_PASSWORD: " + (filled ? "••••" : ""), "s") +
      (filled ? show(t, 2.7, card(40, 330, 270, 78) + tick(66, 369) + text(188, 375, w.filled, "s")) : show(t, 0.6, card(40, 330, 270, 100, "warn") + text(175, 358, "SHOP_PASSWORD", "m") + text(175, 384, w.noValue, "s") + text(175, 410, w.nothing, "s"))) +
      line([[318, 260], [374, 260]], "a") + card(382, 100, 538, 338, "proj") +
      steps.map((s, i) => { const y = 137 + i * 43; return `<circle cx="416" cy="${y - 6}" r="12" class="card"/>` + show(t, at(i), tick(416, y - 6)) + `<g opacity="${t > at(i) ? 1 : 0.45}">` + text(440, y, s[0], "t l") + text(900, y, s[1], "s").replace('class="s"', 'class="s" style="text-anchor:end"') + "</g>"; }).join("") +
      show(t, at(steps.length) + 0.1, card(402, 392, 498, 36, "bot") + text(651, 416, w.ready, "t")) +
      caption(...(filled ? [w.importOne, w.importTwo] : [w.missingOne, w.missingTwo]));
  },
  run(t, w) {
    const way = [[662, 212], [716, 212]], out = [[835, 268], [835, 318]], part = (t - 1.6) % 1.7, on = t > 1.6;
    return place(w) + show(t, 0.9, wires.model + text(864, 299, w.login, "s l")) + (on ? part < 0.7 ? letter(along(way, part / 0.6), "", "#59636e") : part < 1.5 ? letter(along(out, (part - 0.75) / 0.6), "", "#8250df") : "" : "") +
      caption(w.runOne, w.runTwo);
  },
  message(t, w) {
    const i = Math.min(w.hops.length - 1, Math.floor(t / 1.8)), h = w.hops[i], part = (t - i * 1.8) / 0.95, points = ways[h.way];
    return place(w, h.way) + wires.model + letter(along(h.back ? [...points].reverse() : points, part), i + 1) + caption(h.what, h.how);
  } };

// Acts 4 and 5 and the still picture share this place.
const ways = { visitor: [[196, 212], [264, 212]], bots: [[396, 212], [512, 212]], service: [[578, 274], [578, 324]] };
const wires = { model: line([[638, 212], [740, 212]], "p") + line([[835, 248], [835, 338]], "p") };
const place = (w, hot) => card(214, 96, 446, 342, "proj") + text(437, 124, w.container, "t") + card(236, 140, 402, 142) + text(437, 163, w.orca, "s") +
  line([[172, 212], [288, 212]], "w") + line([[372, 212], [536, 212]], "w") + line([[578, 254], [578, 342]], "w") +
  bot(330, 212, "waiter", hot === "visitor" || hot === "bots") + bot(578, 212, "fruit", hot === "bots" || hot === "service") + label(476, 342, 164, 72, w.service, ":" + w.port, "card", hot === "service") +
  card(236, 342, 158, 72) + text(315, 373, "start.sh", "m") + text(315, 396, w.starts, "s") + line([[394, 378], [470, 378]], "a") +
  label(32, 176, 140, 72, w.visitor, w.chat, "card", hot === "visitor") + label(740, 176, 190, 72, w.proxy, w.holds, "key") + label(740, 338, 190, 72, w.model, w.account, "key");

const frame = (inner, w = W, h = H) => `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${w} ${h}" width="${w}" height="${h}"><style>${STYLE}</style><defs><marker id="e" viewBox="0 0 10 10" refX="8" refY="5" markerWidth="7" markerHeight="7" orient="auto"><path d="M0 0L10 5L0 10Z" fill="#59636e"/></marker></defs>
<rect width="${w}" height="${h}" fill="#f6f8fa"/>${inner}</svg>`;

function draw(time, w) {
  let i = 0, t = time; while (i < ACTS.length - 1 && t >= ACTS[i][1]) t -= ACTS[i++][1];
  const size = (W - 80 - 4 * 8) / 5, bars = ACTS.map(([, s], n) => `<rect x="${40 + n * (size + 8)}" y="18" width="${size}" height="6" rx="3" fill="#d0d7de"/>` + (n <= i ? `<rect x="${40 + n * (size + 8)}" y="18" width="${size * (n < i ? 1 : clamp(t / s))}" height="6" rx="3" fill="#2da44e"/>` : "")).join("");
  return frame(bars + text(W / 2, 68, `${i + 1}  ${w.titles[i]}`, "h") + scenes[ACTS[i][0]](t, w));
}

function overview(w) {      // the five acts in one picture: how it gets there, where it runs, and the way of the message
  const top = w.short.map((s, i) => { const x = 40 + i * 226; return card(x, 74, 202, 86, i === 1 ? "box" : i === 2 ? "proj" : "card") + text(x + 101, 108, `${i + 1}  ${s[0]}`, "t") + text(x + 101, 136, s[1], "s") + (i < 3 ? line([[x + 203, 117], [x + 223, 117]], "a") : ""); }).join("");
  const at = (x, y, n) => `<circle cx="${x}" cy="${y}" r="13" fill="#d4a72c"/><text x="${x}" y="${y + 6}" style="fill:#fff;font-weight:700">${n}</text>`;
  return frame(text(W / 2, 46, w.overview, "h") + top + `<g transform="translate(0 96)">` + place(w) + wires.model +
    at(193, 194, 1) + at(193, 230, 6) + at(454, 194, 2) + at(454, 230, 5) + at(562, 306, 3) + at(594, 306, 4) + "</g>" +
    w.hops.map((h, i) => { const y = 582 + i * 32; return at(60, y - 6, i + 1) + text(86, y, h.what, "t l") + text(W - 40, y, h.how, "s").replace('class="s"', 'class="s" style="text-anchor:end"'); }).join(""), W, 772);
}
