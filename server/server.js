// سيرفر الحكم: هو اللي يوزع ويتأكد من الحركات ويحسب النقاط
const TURN = 5500, GAME = 600000, NEXT = 4000, TARGET = 100;

const rand = n => crypto.getRandomValues(new Uint32Array(1))[0] % n;
const pips = h => h.reduce((s, t) => s + t[0] + t[1], 0);
const send = (ws, m) => { try { ws.send(JSON.stringify(m)); } catch {} };
const clean = p => ({
  name: String(p?.name || "لاعب").slice(0, 16), nat: String(p?.nat || "").slice(0, 20),
  ...(p?.age ? { age: String(p.age).slice(0, 3) } : {}),
  av: Math.min(5, Math.max(0, p?.av | 0)), games: p?.games | 0, wins: p?.wins | 0, losses: p?.losses | 0,
});

class Room {
  constructor(a, b) {
    this.seats = [a, b];
    this.end = Date.now() + GAME;
    this.st = { v: 0, scores: [0, 0], round: 0, done: false };
    a.ws.room = b.ws.room = this;
    [0, 1].forEach(i => { this.seats[i].ws.seat = i; send(this.seats[i].ws, { t: "start", me: i, players: [a.p, b.p] }); });
    this.clock = setTimeout(() => this.timeUp(), GAME);
    this.deal(rand(2));
  }
  deal(turn) {
    const all = [];
    for (let i = 0; i < 7; i++) for (let j = i; j < 7; j++) all.push([i, j]);
    for (let i = all.length - 1; i > 0; i--) { const j = rand(i + 1); [all[i], all[j]] = [all[j], all[i]]; }
    Object.assign(this.st, { hands: [all.slice(0, 7), all.slice(7, 14)], stock: all.slice(14), chain: [], turn, passes: 0, over: "", round: this.st.round + 1 });
    this.push();
  }
  // كل لاعب يستلم قطعه بس، قطع الخصم والبنك أصفار
  push() {
    const s = this.st;
    s.v++;
    clearTimeout(this.timer);
    if (!s.done) this.timer = setTimeout(() => (s.over ? this.deal(s.turn) : this.auto()), s.over ? NEXT : TURN);
    this.seats.forEach((seat, me) => send(seat.ws, {
      t: "state", game_ms: Math.max(0, this.end - Date.now()),
      st: { ...s, hands: s.hands.map((h, i) => (i === me ? h : h.map(() => 0))), stock: s.stock.map(() => 0) },
    }));
  }
  ends() { const c = this.st.chain; return c.length ? [c[0][0], c[c.length - 1][1]] : []; }
  fits(t) { const e = this.ends(); return !e.length || e.some(v => t.includes(v)); }
  play(me, i, left) {
    const s = this.st;
    if (s.done || s.over || s.turn !== me || !Number.isInteger(i)) return;
    const t = s.hands[me][i];
    if (!t) return;
    if (!s.chain.length) s.chain.push(t);
    else {
      const end = this.ends()[left ? 0 : 1];
      if (!t.includes(end)) return;
      const other = t[0] === end ? t[1] : t[0];
      if (left) s.chain.unshift([other, end]);
      else s.chain.push([end, other]);
    }
    s.hands[me].splice(i, 1);
    s.passes = 0;
    if (!s.hands[me].length) this.win(me, pips(s.hands[1 - me]));
    else s.turn = 1 - me;
    this.push();
  }
  draw(me) {
    const s = this.st;
    if (s.done || s.over || s.turn !== me || s.hands[me].some(t => this.fits(t))) return;
    if (s.stock.length) s.hands[me].push(s.stock.pop());
    else {
      s.turn = 1 - me;
      if (++s.passes >= 2) {
        const a = pips(s.hands[0]), b = pips(s.hands[1]);
        if (a === b) s.over = "انسدت وتعادل";
        else this.win(a < b ? 0 : 1, Math.max(a, b));
      }
    }
    this.push();
  }
  // يلعب بدل اللاعب إذا خلص وقته
  auto() {
    const s = this.st, me = s.turn;
    let best = -1, value = -1;
    s.hands[me].forEach((t, i) => {
      const v = t[0] + t[1] + (t[0] === t[1] ? 20 : 0);
      if (this.fits(t) && v > value) { best = i; value = v; }
    });
    if (best < 0) return this.draw(me);
    this.play(me, best, this.ends().length > 0 && s.hands[me][best].includes(this.ends()[0]));
  }
  name(i) { return this.seats[i].p.name; }
  win(w, points) {
    const s = this.st;
    s.scores[w] += points;
    s.turn = w;
    s.done = s.scores[w] >= TARGET;
    s.over = `${this.name(w)} ${s.done ? "فاز باللعبة 🏆" : "أخذ الجولة"} (+${points})`;
    if (s.done) clearTimeout(this.clock);
  }
  timeUp() {
    const s = this.st, [a, b] = s.scores;
    if (s.done) return;
    s.done = true;
    s.over = a === b ? "انتهى الوقت: تعادل" : `انتهى الوقت: الفائز ${this.name(a > b ? 0 : 1)} 🏆`;
    this.push();
  }
  close() { clearTimeout(this.timer); clearTimeout(this.clock); }
}

export class Hall {
  waiting = null;
  async fetch(req) {
    if (req.headers.get("Upgrade") !== "websocket") return new Response("Domino server OK");
    const [client, ws] = Object.values(new WebSocketPair());
    ws.accept();
    ws.addEventListener("message", e => this.on(ws, e.data));
    ws.addEventListener("close", () => this.gone(ws));
    ws.addEventListener("error", () => this.gone(ws));
    return new Response(null, { status: 101, webSocket: client });
  }
  on(ws, data) {
    let m;
    try { if (data.length > 600) return; m = JSON.parse(data); } catch { return; }
    const room = ws.room;
    if (m?.t === "join" && !room && this.waiting?.ws !== ws) {
      const me = { ws, p: clean(m.p) };
      if (this.waiting) { const other = this.waiting; this.waiting = null; new Room(other, me); }
      else this.waiting = me;
    } else if (!room) return;
    else if (m.t === "play") room.play(ws.seat, m.i, !!m.left);
    else if (m.t === "draw") room.draw(ws.seat);
    else if (m.t === "msg" && Date.now() - (ws.said || 0) > 1500) {
      ws.said = Date.now();
      send(room.seats[1 - ws.seat].ws, { t: "msg", i: m.i | 0 });
    }
  }
  gone(ws) {
    if (this.waiting?.ws === ws) this.waiting = null;
    const room = ws.room;
    if (!room) return;
    ws.room = null;
    const other = room.seats[1 - ws.seat].ws;
    other.room = null;
    room.close();
    send(other, { t: "gone", won: !room.st.done });
  }
}

export default { fetch: (req, env) => env.HALL.get(env.HALL.idFromName("main")).fetch(req) };
