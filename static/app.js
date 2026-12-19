// Kitchen dashboard page. Runs in the browser on the Pi.
let cfg = {};
const $ = (id) => document.getElementById(id);

// Weather pictures, drawn here (no emoji font needed on the Pi).
const SUN = (cx, cy, r) => `<g stroke="#e0a21b" stroke-width="2.2" stroke-linecap="round">${[0,45,90,135,180,225,270,315].map(a => {
  const c = Math.cos(a * Math.PI / 180), s = Math.sin(a * Math.PI / 180);
  return `<line x1="${cx + c * (r + 3)}" y1="${cy + s * (r + 3)}" x2="${cx + c * (r + 7)}" y2="${cy + s * (r + 7)}"/>`; }).join("")}</g>
  <circle cx="${cx}" cy="${cy}" r="${r}" fill="#f7c948" stroke="#e0a21b" stroke-width="1.5"/>`;
const CLOUD = (dark) => `<path d="M13 37h22a8 8 0 0 0 0-16 11 11 0 0 0-21-2 8.5 8.5 0 0 0-1 18z" fill="${dark ? "#c9b3bb" : "#fbeff0"}" stroke="#3d1f2a" stroke-width="1.8" stroke-linejoin="round"/>`;
const DROPS = (n) => `<g stroke="#2f62a8" stroke-width="2.4" stroke-linecap="round">${[16, 24, 32].slice(0, n).map(x => `<line x1="${x}" y1="41" x2="${x - 2}" y2="46"/>`).join("")}</g>`;
const FLAKES = `<g fill="#ffffff" stroke="#3d1f2a" stroke-width="1">${[16, 24, 32].map((x, i) => `<circle cx="${x}" cy="${i % 2 ? 45 : 42}" r="3"/>`).join("")}</g>`;
const BOLT = `<path d="M26 33l-7 9h6l-4 7 10-11h-6l4-5z" fill="#f7c948" stroke="#b5800f" stroke-width="1"/>`;
const FOG = `<g stroke="#3d1f2a" stroke-width="2.2" stroke-linecap="round" opacity=".7"><line x1="9" y1="41" x2="39" y2="41"/><line x1="13" y1="46" x2="35" y2="46"/></g>`;
const svg = (inner) => `<svg viewBox="0 0 48 48" class="wxsvg" aria-hidden="true">${inner}</svg>`;
const PIC = {
  sun: svg(SUN(24, 24, 9)),
  partsun: svg(SUN(31, 17, 7) + CLOUD()),
  cloud: svg(CLOUD(true)),
  fog: svg(CLOUD(true) + FOG),
  drizzle: svg(SUN(33, 14, 6) + CLOUD() + DROPS(2)),
  rain: svg(CLOUD(true) + DROPS(3)),
  snow: svg(CLOUD() + FLAKES),
  storm: svg(CLOUD(true) + BOLT),
  unknown: svg(CLOUD()),
};
// Open-Meteo weather codes -> [picture, words]
const WX = {
  0: ["sun", "Clear"], 1: ["partsun", "Mostly clear"], 2: ["partsun", "Partly cloudy"], 3: ["cloud", "Cloudy"],
  45: ["fog", "Fog"], 48: ["fog", "Freezing fog"],
  51: ["drizzle", "Light drizzle"], 53: ["drizzle", "Drizzle"], 55: ["rain", "Heavy drizzle"],
  56: ["rain", "Freezing drizzle"], 57: ["rain", "Freezing drizzle"],
  61: ["drizzle", "Light rain"], 63: ["rain", "Rain"], 65: ["rain", "Heavy rain"],
  66: ["rain", "Freezing rain"], 67: ["rain", "Freezing rain"],
  71: ["snow", "Light snow"], 73: ["snow", "Snow"], 75: ["snow", "Heavy snow"], 77: ["snow", "Snow grains"],
  80: ["drizzle", "Showers"], 81: ["rain", "Showers"], 82: ["storm", "Heavy showers"],
  85: ["snow", "Snow showers"], 86: ["snow", "Snow showers"],
  95: ["storm", "Thunderstorm"], 96: ["storm", "Thunderstorm, hail"], 99: ["storm", "Thunderstorm, hail"],
};
const wx = (code) => { const [k, words] = WX[code] || ["unknown", ""]; return [PIC[k], words]; };
const esc = (s) => s.replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]));
// "7:00 – 8:30 PM", "11:00 AM – 1:00 PM", or "10:00 PM – Sat 1:00 AM". Start time alone if no end.
function timeRange(start, end) {
  const t = (d) => d.toLocaleTimeString("en-US", { hour12: true, hour: "numeric", minute: "2-digit" });
  const s = new Date(start), e = end ? new Date(end) : null;
  if (!e || isNaN(e) || e <= s) return t(s);
  if (localDay(e) !== localDay(s))
    return `${t(s)} – ${e.toLocaleDateString("en-US", { weekday: "short" })} ${t(e)}`;
  const [ts, te] = [t(s), t(e)];
  return ts.slice(-2) === te.slice(-2) ? `${ts.slice(0, -3)} – ${te}` : `${ts} – ${te}`;
}
const localDay = (d) => d.toLocaleDateString("en-CA"); // YYYY-MM-DD in local time

async function getJSON(url) {
  const r = await fetch(url, { cache: "no-store" });
  if (!r.ok) throw new Error(url + " " + r.status);
  return r.json();
}

// ---- Clock ----
function tickClock() {
  const now = new Date();
  $("clock").textContent = now.toLocaleTimeString("en-US", { hour12: true, hour: "numeric", minute: "2-digit" });
  $("date").textContent = now.toLocaleDateString("en-US", { weekday: "long", month: "long", day: "numeric" });
  $("otherclocks").innerHTML = (cfg.clocks || []).map((c) => {
    const t = now.toLocaleTimeString("en-US", { hour12: true, hour: "numeric", minute: "2-digit", timeZone: c.timezone });
    const day = now.toLocaleDateString("en-US", { weekday: "short", timeZone: c.timezone });
    const sameDay = day === now.toLocaleDateString("en-US", { weekday: "short" });
    return `<div class="oclock"><div class="t">${t}</div><div class="l">${esc(c.label)}${sameDay ? "" : " · " + day}</div></div>`;
  }).join("");
}

// ---- Weather ----
async function loadWeather() {
  const imperial = (cfg.units || "imperial") === "imperial";
  const url = "https://api.open-meteo.com/v1/forecast"
    + `?latitude=${cfg.latitude}&longitude=${cfg.longitude}`
    + "&current=temperature_2m,weather_code,apparent_temperature"
    + "&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max"
    + `&temperature_unit=${imperial ? "fahrenheit" : "celsius"}&timezone=auto&forecast_days=5`;
  try {
    const w = await getJSON(url);
    const [icon, words] = wx(w.current.weather_code);
    $("now").innerHTML = `<span class="icon">${icon}</span>
      <span class="big">${Math.round(w.current.temperature_2m)}°</span>
      <span>${words}<br><small style="color:var(--muted)">Feels ${Math.round(w.current.apparent_temperature)}°${cfg.place_name ? " · " + esc(cfg.place_name) : ""}</small></span>`;
    $("forecast").innerHTML = w.daily.time.map((day, i) => {
      const name = i === 0 ? "Today" : new Date(day + "T12:00").toLocaleDateString("en-US", { weekday: "short" });
      const rain = w.daily.precipitation_probability_max[i];
      return `<div><div class="day">${name}</div>
        <div class="icon">${wx(w.daily.weather_code[i])[0]}</div>
        <div class="temps">${Math.round(w.daily.temperature_2m_max[i])}° <span class="lo">${Math.round(w.daily.temperature_2m_min[i])}°</span></div>
        <div class="rain">${rain >= 20 ? rain + "%" : "&nbsp;"}</div></div>`;
    }).join("");
  } catch (e) {
    console.log("weather failed", e);
  }
}

// ---- Calendar ----
async function loadEvents() {
  let events;
  try { events = await getJSON("/api/events"); } catch (e) { console.log(e); return; }
  const today = localDay(new Date());
  const tomorrow = localDay(new Date(Date.now() + 864e5));
  const byDay = {};
  for (const ev of events) {
    // All-day events can span several days; show them on each day from today on.
    if (ev.all_day) {
      let d = new Date(ev.start + "T12:00");
      const end = new Date(ev.end + "T12:00");
      do {
        const key = localDay(d);
        if (key >= today) (byDay[key] ||= []).push(ev);
        d = new Date(d.getTime() + 864e5);
      } while (d < end);
    } else {
      const key = localDay(new Date(ev.start));
      if (key >= today) (byDay[key] ||= []).push(ev);
    }
  }
  const days = Object.keys(byDay).sort();
  if (!days.length) { $("agenda").innerHTML = '<div class="empty">Nothing on the calendar this week.</div>'; return; }
  $("agenda").innerHTML = days.map((key) => {
    const label = key === today ? "Today" : key === tomorrow ? "Tomorrow"
      : new Date(key + "T12:00").toLocaleDateString("en-US", { weekday: "long", month: "short", day: "numeric" });
    const items = byDay[key].map((ev) => {
      const time = ev.all_day ? "All day" : timeRange(ev.start, ev.end);
      return `<div class="event" style="--c:${esc(ev.color)}"><span class="time">${time}</span><span>${esc(ev.title)}</span></div>`;
    }).join("");
    return `<div class="dayhead${key === today ? " today" : ""}">${label}</div>${items}`;
  }).join("");
}

// ---- Photos ----
let photos = [], photoIndex = 0, front = "photoA";
async function loadPhotos() {
  try { photos = await getJSON("/api/photos"); } catch (e) { photos = []; }
  photoIndex = 0;
}
function nextPhoto() {
  if (!photos.length) return;
  const back = front === "photoA" ? "photoB" : "photoA";
  const img = $(back);
  img.onload = () => { $(back).classList.add("show"); $(front).classList.remove("show"); front = back; };
  img.src = "/photos/" + photos[photoIndex % photos.length];
  photoIndex++;
  if (photoIndex >= photos.length) loadPhotos(); // reshuffle and pick up new photos
}

// ---- Night mode: black screen overnight, tap to peek for 2 minutes ----
let wakeUntil = 0;
const minutes = (hhmm) => { const [h, m] = hhmm.split(":").map(Number); return h * 60 + m; };
function checkNight() {
  if (!cfg.night_start || !cfg.night_end) return;
  const now = new Date(), t = now.getHours() * 60 + now.getMinutes();
  const s = minutes(cfg.night_start), e = minutes(cfg.night_end);
  const isNight = s > e ? (t >= s || t < e) : (t >= s && t < e);
  $("night").hidden = !(isNight && Date.now() > wakeUntil);
}
$("night").addEventListener("pointerdown", () => { wakeUntil = Date.now() + 120000; checkNight(); });

// ---- Screen rotation ----
// Many touch monitors are "landscape" to the Pi even when hung tall. We turn the
// page itself, so touch lines up with no system settings. Tap the top-left
// corner 3 times quickly to try the next direction; the choice is remembered.
const ROTATIONS = [90, 270, 0, 180];
let rotation = 0;
function applyRotation() {
  const W = innerWidth, H = innerHeight, root = $("root");
  const sideways = rotation === 90 || rotation === 270;
  const w = sideways ? H : W, h = sideways ? W : H;
  Object.assign(root.style, { width: w + "px", height: h + "px", transformOrigin: "0 0",
    transform: { 0: "none", 90: `translate(${W}px,0) rotate(90deg)`, 180: `translate(${W}px,${H}px) rotate(180deg)`,
                 270: `translate(0,${H}px) rotate(270deg)` }[rotation] });
  root.style.setProperty("--vw", w / 100 + "px");
  root.style.setProperty("--vh", h / 100 + "px");
  root.style.setProperty("--vmin", Math.min(w, h) / 100 + "px");
  document.body.classList.toggle("portrait", h > w);
}
function initRotation() {
  const saved = localStorage.getItem("rotation");
  const setting = cfg.rotate ?? "auto";
  if (saved !== null) rotation = Number(saved);
  else if (setting === "auto") rotation = innerWidth > innerHeight ? 90 : 0;  // screen hangs tall
  else rotation = Number(setting);
  applyRotation();
  addEventListener("resize", applyRotation);
}
let rotTaps = [];
$("rotbtn").addEventListener("pointerdown", () => {
  const now = Date.now();
  rotTaps = rotTaps.filter((t) => now - t < 1200).concat(now);
  if (rotTaps.length >= 3) {
    rotTaps = [];
    rotation = ROTATIONS[(ROTATIONS.indexOf(rotation) + 1) % ROTATIONS.length];
    localStorage.setItem("rotation", rotation);
    applyRotation();
  }
});
// Turn a finger movement on the glass into a movement on the (maybe turned) page.
function toPage(dx, dy) {
  return { 0: [dx, dy], 90: [dy, -dx], 180: [-dx, -dy], 270: [-dy, dx] }[rotation];
}

// ---- Calendar touch: drag to scroll, pinch to zoom, A-/A+ buttons ----
const agenda = $("agenda");
let zoom = 1, lastTouch = Date.now();
const setZoom = (z) => { zoom = Math.min(3, Math.max(0.6, z)); agenda.style.setProperty("--zoom", zoom); };
$("zoomIn").addEventListener("click", () => { setZoom(zoom + 0.2); lastTouch = Date.now(); });
$("zoomOut").addEventListener("click", () => { setZoom(zoom - 0.2); lastTouch = Date.now(); });

const pointers = new Map();
let pinchStart = null, last = null, velocity = 0;
const gap = () => { const [a, b] = [...pointers.values()]; return Math.hypot(a.x - b.x, a.y - b.y); };
agenda.addEventListener("pointerdown", (e) => {
  agenda.setPointerCapture?.(e.pointerId);
  pointers.set(e.pointerId, { x: e.clientX, y: e.clientY });
  lastTouch = Date.now(); velocity = 0;
  if (pointers.size === 2) { pinchStart = { d: gap(), z: zoom }; last = null; }
  else if (pointers.size === 1) { last = { x: e.clientX, y: e.clientY, t: Date.now() }; }
});
agenda.addEventListener("pointermove", (e) => {
  if (!pointers.has(e.pointerId)) return;
  pointers.set(e.pointerId, { x: e.clientX, y: e.clientY });
  lastTouch = Date.now();
  if (pinchStart && pointers.size === 2) { setZoom(pinchStart.z * gap() / pinchStart.d); return; }
  if (last) {
    const [, dy] = toPage(e.clientX - last.x, e.clientY - last.y);
    agenda.scrollTop -= dy;
    const dt = Math.max(1, Date.now() - last.t);
    velocity = -dy / dt;
    last = { x: e.clientX, y: e.clientY, t: Date.now() };
  }
});
const lift = (e) => {
  pointers.delete(e.pointerId);
  if (pointers.size < 2) pinchStart = null;
  if (!pointers.size) {
    last = null;
    // a little momentum after a flick
    const glide = () => { if (Math.abs(velocity) < 0.02) return; agenda.scrollTop += velocity * 16; velocity *= 0.94; requestAnimationFrame(glide); };
    glide();
  }
};
["pointerup", "pointercancel"].forEach((t) => agenda.addEventListener(t, lift));
// Stop the browser from zooming the whole page; only the calendar zooms.
document.addEventListener("touchmove", (e) => { if (e.touches.length > 1) e.preventDefault(); }, { passive: false });
// After 2 minutes untouched, go back to normal size and scroll to today.
setInterval(() => { if (Date.now() - lastTouch > 120000) { setZoom(1); agenda.scrollTo({ top: 0, behavior: "smooth" }); } }, 10000);

// ---- Todoist checklists (menu, kids) ----
// Tap an item to check it off in Todoist; tap again within a few minutes to undo.
const recentlyDone = new Map(); // task id -> {text, indent, at}
let listsData = [], kidsData = [];
async function loadLists() {
  try { [listsData, kidsData] = await Promise.all([getJSON("/api/lists"), getJSON("/api/kids")]); } catch (e) { return; }
  renderLists();
}
function renderLists() {
  const now = Date.now();
  for (const [id, d] of recentlyDone) if (now - d.at > 5 * 60000) recentlyDone.delete(id);
  const keep = [...document.querySelectorAll("#menulists .scroller, #kidsrow .scroller")].map((el) => el.scrollTop);
  $("menulists").innerHTML = listsData.map((lst, i) => {
    const ids = new Set(lst.items.map((t) => t.id));
    const rows = lst.items.map((t) => ({ ...t, done: recentlyDone.has(t.id) }));
    for (const [id, d] of recentlyDone) if (d.list === i && !ids.has(id)) rows.push({ id, text: d.text, indent: d.indent, done: true });
    const body = lst.error ? `<div class="note">${esc(lst.error)}</div>`
      : rows.length ? rows.map((t) => `<div class="item${t.indent ? " sub" : ""}${t.done ? " done" : ""}" data-id="${esc(t.id)}" data-list="${i}"><span class="box"></span><span>${esc(t.text)}</span></div>`).join("")
      : '<div class="note">All done!</div>';
    return `<div class="list"><h2>${esc(lst.title)}</h2><div class="scroller">${body}</div></div>`;
  }).join("");
  $("kidsrow").innerHTML = kidsData.map((k) => {
    const all = k.tasks.length && k.tasks.every((t) => t.done);
    const rows = k.tasks.map((t) => `<div class="item${t.done ? " done" : ""}" data-kid="${esc(k.name)}" data-task="${esc(t.text)}"><span class="box"></span><span>${esc(t.text)}</span></div>`).join("");
    return `<div class="list kid"><h2>${esc(k.name)}${all ? " ⭐" : ""}</h2><div class="scroller">${rows}</div></div>`;
  }).join("");
  document.querySelectorAll("#menulists .scroller, #kidsrow .scroller").forEach((el, i) => { el.scrollTop = keep[i] || 0; dragScroll(el); });
}
async function toggleItem(el) {
  if (el.dataset.kid) {  // kids' daily list, kept on the Pi
    el.classList.toggle("done");
    try {
      await fetch("/api/kids/toggle", { method: "POST", headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ kid: el.dataset.kid, task: el.dataset.task }) });
      kidsData = await getJSON("/api/kids");
    } catch (e) { el.classList.toggle("done"); }
    renderLists();
    return;
  }
  const id = el.dataset.id, list = Number(el.dataset.list);
  const wasDone = el.classList.contains("done");
  el.classList.toggle("done");
  if (wasDone) recentlyDone.delete(id);
  else recentlyDone.set(id, { text: el.textContent, indent: el.classList.contains("sub") ? 1 : 0, list, at: Date.now() });
  try {
    const r = await fetch(wasDone ? "/api/lists/reopen" : "/api/lists/close",
      { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ id }) });
    if (!(await r.json()).ok) throw new Error("not saved");
  } catch (e) {
    el.classList.toggle("done"); // put it back if Todoist didn't take it
    if (wasDone) recentlyDone.set(id, { text: el.textContent, list, at: Date.now() }); else recentlyDone.delete(id);
  }
}
// Drag to scroll a list; a short tap (no drag) toggles the item under the finger.
function dragScroll(el) {
  let start = null, last = null, moved = 0;
  el.addEventListener("pointerdown", (e) => {
    el.setPointerCapture?.(e.pointerId);
    start = last = { x: e.clientX, y: e.clientY }; moved = 0;
  });
  el.addEventListener("pointermove", (e) => {
    if (!last) return;
    const [, dy] = toPage(e.clientX - last.x, e.clientY - last.y);
    el.scrollTop -= dy; moved += Math.abs(dy);
    last = { x: e.clientX, y: e.clientY };
  });
  const up = (e) => {
    if (start && moved < 12 && e.type === "pointerup") {
      const hit = document.elementFromPoint(e.clientX, e.clientY)?.closest(".item");
      if (hit && el.contains(hit)) toggleItem(hit);
    }
    start = last = null;
  };
  el.addEventListener("pointerup", up);
  el.addEventListener("pointercancel", up);
}

// ---- Apple sign-in for the iCloud Favorites photos (about every 2 months) ----
let appleCode = "", appleShown = "";
async function checkApple() {
  let st; try { st = await getJSON("/api/icloud"); } catch (e) { return; }
  const box = $("applebox");
  const show = st.status === "needs_signin" || st.status === "needs_code" ? st.status : "";
  if (show === appleShown) return;
  appleShown = show; appleCode = "";
  box.hidden = !show;
  if (show === "needs_signin") {
    box.querySelector(".msg").textContent = "Family photos: Apple needs you to sign in again.";
    box.querySelector(".code").textContent = "";
    box.querySelector(".pad").innerHTML = '<button class="wide" data-k="signin">Send a code to my iPhone</button>';
  } else if (show === "needs_code") {
    box.querySelector(".msg").textContent = "Type the 6-digit code Apple just sent to your iPhone.";
    box.querySelector(".code").textContent = "______";
    box.querySelector(".pad").innerHTML = [1,2,3,4,5,6,7,8,9,"⌫",0,"✓"].map((k) => `<button data-k="${k}">${k}</button>`).join("");
  }
}
$("applebox").addEventListener("click", async (e) => {
  const k = e.target.closest("button")?.dataset.k; if (!k) return;
  const post = (url, body) => fetch(url, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body || {}) });
  if (k === "signin") { $("applebox").querySelector(".msg").textContent = "Asking Apple for a code…"; await post("/api/icloud/signin"); return; }
  if (k === "⌫") appleCode = appleCode.slice(0, -1);
  else if (k === "✓") { if (appleCode.length === 6) { await post("/api/icloud/code", { code: appleCode }); $("applebox").hidden = true; appleShown = "sent"; setTimeout(() => { appleShown = ""; }, 20000); } return; }
  else if (appleCode.length < 6) appleCode += k;
  $("applebox").querySelector(".code").textContent = appleCode.padEnd(6, "_");
});

// ---- Start ----
(async function start() {
  cfg = await getJSON("/api/config");
  if (cfg.problem) {
    const b = document.createElement("div");
    b.id = "problem"; b.textContent = "⚠ " + cfg.problem;
    $("root").appendChild(b);
  }
  initRotation();
  checkParty(); setInterval(checkParty, 60000);
  tickClock(); setInterval(tickClock, 1000);
  loadWeather(); setInterval(loadWeather, 15 * 60000);
  loadEvents(); setInterval(loadEvents, 5 * 60000);
  await loadPhotos(); nextPhoto(); setInterval(nextPhoto, (cfg.photo_seconds || 20) * 1000);
  loadLists(); setInterval(loadLists, 30000);
  checkApple(); setInterval(checkApple, 5000);
  checkNight(); setInterval(checkNight, 30000);
  checkVersion(); setInterval(checkVersion, 5 * 60000);
  // Reload the whole page once a day at 3 AM to pick up any updates.
  setInterval(() => { const n = new Date(); if (n.getHours() === 3 && n.getMinutes() === 0) location.reload(); }, 60000);
})();

// ---- Keep the screen awake: ask the browser for a "screen wake lock" ----
async function keepAwake() {
  try { if ("wakeLock" in navigator) await navigator.wakeLock.request("screen"); } catch (e) {}
}
keepAwake();
document.addEventListener("visibilitychange", () => { if (!document.hidden) keepAwake(); });
setInterval(keepAwake, 10 * 60 * 1000);

// ---- Automatic updates: reload when a new version is installed; say so if updates stop ----
let myVersion = null;
async function checkVersion() {
  try {
    const v = await getJSON("/api/version");
    if (myVersion === null) myVersion = v.version;
    else if (v.version !== myVersion) { location.reload(); return; }
    let b = document.getElementById("updprob");
    if (v.update_problem && !b) { b = document.createElement("div"); b.id = "updprob"; $("root").appendChild(b); }
    if (b) { b.textContent = v.update_problem ? "⚠ " + v.update_problem : ""; b.hidden = !v.update_problem; }
  } catch (e) {}
}

// ---- Party look: during settings "party" the clock and weather give way to "Merry Christmas" ----
async function checkParty() {
  try { const m = await getJSON("/api/mode"); document.body.classList.toggle("xmas", m.mode === "party"); } catch (e) {}
}
