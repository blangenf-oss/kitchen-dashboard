// Holiday party screen: "Merry Christmas" and a big Spotify now-playing pane.
// Shown instead of the normal dashboard while settings "party" is on; it goes back by itself.
const $ = (id) => document.getElementById(id);
let cfg = {};

// ---- Clock ----
function tickClock() {
  $("clock").textContent = new Date().toLocaleTimeString("en-US", { hour: "numeric", minute: "2-digit", hour12: true });
}

// ---- Screen rotation (same as the normal screen; remembers the same choice) ----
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
  sizeSnow();
}
// Choose the turn. In "auto", decide from the window's shape every time it changes: the
// browser can open small (taller than wide) and only then go full screen, and a choice made
// at that first moment would leave the page sideways.
function pickRotation() {
  const saved = localStorage.getItem("rotation");
  const setting = cfg.rotate ?? "auto";
  if (saved !== null) return Number(saved);
  if (setting === "auto") return innerWidth > innerHeight ? 90 : 0;  // screen hangs tall
  return Number(setting);
}
function initRotation() {
  rotation = pickRotation();
  applyRotation();
  const recheck = () => { const r = pickRotation(); if (r !== rotation) rotation = r; applyRotation(); };
  addEventListener("resize", recheck);
  setInterval(() => { if (pickRotation() !== rotation) recheck(); }, 5000);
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

// ---- Gentle snow ----
const snow = $("snow"), ctx = snow.getContext("2d");
let flakes = [];
function sizeSnow() {
  snow.width = $("root").clientWidth; snow.height = $("root").clientHeight;
  flakes = Array.from({ length: 70 }, () => ({ x: Math.random() * snow.width, y: Math.random() * snow.height,
    r: 1 + Math.random() * 3, s: 0.3 + Math.random() * 0.9, d: Math.random() * 6.28 }));
}
function drawSnow() {
  ctx.clearRect(0, 0, snow.width, snow.height);
  ctx.fillStyle = "rgba(255,255,255,0.75)";
  ctx.beginPath();
  for (const f of flakes) {
    f.y += f.s; f.d += 0.01; f.x += Math.sin(f.d) * 0.4;
    if (f.y > snow.height + 5) { f.y = -5; f.x = Math.random() * snow.width; }
    ctx.moveTo(f.x, f.y); ctx.arc(f.x, f.y, f.r, 0, 6.28);
  }
  ctx.fill();
  requestAnimationFrame(drawSnow);
}

// ---- Spotify ----
const PLAY = '<path d="M16 10l24 14-24 14z"/>';
const PAUSE = '<path d="M14 10h7v28h-7zM27 10h7v28h-7z"/>';
let st = null, fetchedAt = 0, shownCover = "";
const fmt = (ms) => { const s = Math.max(0, Math.floor(ms / 1000)); return `${Math.floor(s / 60)}:${String(s % 60).padStart(2, "0")}`; };

async function loadStatus() {
  let r;
  try { r = await (await fetch("/api/spotify/status", { cache: "no-store" })).json(); } catch (e) { return; }
  st = r.status; fetchedAt = Date.now();
  $("nospeaker").hidden = r.speaker;
  $("pair").hidden = !(r.pair && r.pair.code);
  document.body.classList.toggle("pairing", !$("pair").hidden);
  if (r.pair && r.pair.code) $("paircode").textContent = r.pair.code;
  const t = st && !st.stopped && st.track;
  document.body.classList.toggle("idle", !t);
  if (!t) { setCover(""); return; }
  $("title").textContent = t.name || "";
  $("artist").textContent = (t.artist_names || []).join(", ");
  $("playicon").innerHTML = st.paused ? PLAY : PAUSE;
  setCover(t.album_cover_url || "");
  const steps = st.volume_steps || 100;
  $("volfill").style.width = Math.round(100 * (st.volume || 0) / steps) + "%";
}
function setCover(url) {
  if (url === shownCover) return;
  shownCover = url;
  $("cover").style.display = url ? "block" : "none";
  $("noart").style.display = url ? "none" : "flex";
  if (url) $("cover").src = url;
  $("blur").style.backgroundImage = url ? `url("${url}")` : "none";
}
function tickProgress() {
  const t = st && !st.stopped && st.track;
  if (!t) return;
  const pos = Math.min(t.duration, t.position + (st.paused ? 0 : Date.now() - fetchedAt));
  $("fill").style.width = (t.duration ? 100 * pos / t.duration : 0) + "%";
  $("pos").textContent = fmt(pos);
  $("dur").textContent = fmt(t.duration);
}
async function send(cmd, body) {
  try {
    await fetch("/api/spotify/player/" + cmd, { method: "POST",
      headers: { "Content-Type": "application/json" }, body: body ? JSON.stringify(body) : undefined });
  } catch (e) { /* the next status check shows the truth */ }
  setTimeout(loadStatus, 300);
}
$("play").addEventListener("click", () => send("playpause"));
$("next").addEventListener("click", () => send("next"));
$("prev").addEventListener("click", () => send("prev"));
const volStep = () => Math.max(1, Math.round((st?.volume_steps || 100) / 10));
$("volup").addEventListener("click", () => send("volume", { volume: volStep(), relative: true }));
$("voldown").addEventListener("click", () => send("volume", { volume: -volStep(), relative: true }));

// ---- Go back to the normal screen when the party ends, or after an update ----
let myVersion = null;
async function checkMode() {
  try {
    const m = await (await fetch("/api/mode", { cache: "no-store" })).json();
    if (m.mode !== "party") { location.href = "/"; return; }
    const v = await (await fetch("/api/version", { cache: "no-store" })).json();
    if (myVersion === null) myVersion = v.version; else if (v.version !== myVersion) location.reload();
  } catch (e) { /* helper restarting; try again soon */ }
}

(async function start() {
  try { cfg = await (await fetch("/api/config")).json(); } catch (e) { cfg = {}; }
  initRotation();
  $("spname").textContent = cfg.spotify_name || "Kitchen";
  tickClock(); setInterval(tickClock, 1000);
  requestAnimationFrame(drawSnow);
  loadStatus(); setInterval(loadStatus, 1500);
  setInterval(tickProgress, 250);
  checkMode(); setInterval(checkMode, 30000);
  if ("wakeLock" in navigator) { const lock = () => navigator.wakeLock.request("screen").catch(() => {}); lock(); setInterval(lock, 600000); }
})();
