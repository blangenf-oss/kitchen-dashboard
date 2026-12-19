// Spotify pane. The Pi is a Spotify Connect speaker; this page shows what is
// playing and sends taps (play, skip, volume, playlist) to the little server,
// which passes them on to Spotify. While music plays, the pane covers the photo
// slideshow; photos come back 2 minutes after the music stops.
(function () {
  const $ = (id) => document.getElementById(id);
  const esc = (s) => String(s ?? "").replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]));
  const icon = (d, fill = "currentColor") => `<svg class="ico" viewBox="0 0 24 24" fill="${fill}" aria-hidden="true">${d}</svg>`;
  const ICON = {
    note: icon('<path d="M9 18.5a3 3 0 1 1-2-2.83V5.2l12-2.7v12.5a3 3 0 1 1-2-2.83V7.1L9 8.9z"/>'),
    play: icon('<path d="M7 4.5v15l13-7.5z"/>'),
    pause: icon('<rect x="5.5" y="4" width="4.5" height="16" rx="1.2"/><rect x="14" y="4" width="4.5" height="16" rx="1.2"/>'),
    next: icon('<path d="M4 5v14l10-7zM16 5h3v14h-3z"/>'),
    prev: icon('<path d="M20 5v14l-10-7zM5 5h3v14H5z"/>'),
    voldown: icon('<path d="M3 9.5h4l5-4.5v14l-5-4.5H3z"/><rect x="15" y="11" width="7" height="2.2" rx="1"/>'),
    volup: icon('<path d="M3 9.5h4l5-4.5v14l-5-4.5H3z"/><rect x="15" y="11" width="7" height="2.2" rx="1"/><rect x="17.4" y="8.5" width="2.2" height="7" rx="1"/>'),
    list: icon('<rect x="3" y="5" width="12" height="2.2" rx="1"/><rect x="3" y="10" width="12" height="2.2" rx="1"/><rect x="3" y="15" width="8" height="2.2" rx="1"/><path d="M19 12.8a2.3 2.3 0 1 1-1.5-2.1V3.5l4 1.3v1.9l-2.5-.8z"/>'),
    close: icon('<path d="M5.6 4.2 12 10.6l6.4-6.4 1.4 1.4-6.4 6.4 6.4 6.4-1.4 1.4-6.4-6.4-6.4 6.4-1.4-1.4 6.4-6.4-6.4-6.4z"/>'),
  };
  const HOLD_MS = 2 * 60000; // keep the pane up this long after the music stops
  let st = null, lastPlaying = 0, pickerTimer = null;

  $("musicbtn").innerHTML = ICON.note;
  document.querySelector("#music .pick").innerHTML = ICON.list;
  document.querySelector('#music [data-act="prev"]').innerHTML = ICON.prev;
  document.querySelector('#music [data-act="next"]').innerHTML = ICON.next;
  document.querySelector('#music [data-act="voldown"]').innerHTML = ICON.voldown;
  document.querySelector('#music [data-act="volup"]').innerHTML = ICON.volup;
  document.querySelector("#picker .head button").innerHTML = ICON.close;

  const mmss = (ms) => { const s = Math.max(0, Math.round((ms || 0) / 1000)); return `${Math.floor(s / 60)}:${String(s % 60).padStart(2, "0")}`; };

  function render() {
    if (!st || !st.enabled) { $("music").hidden = true; $("musicbtn").hidden = true; return; }
    $("musicbtn").hidden = false;
    if (st.playing) lastPlaying = Date.now();
    const show = !!st.track && (st.playing || Date.now() - lastPlaying < HOLD_MS);
    $("music").hidden = !show;
    $("musicbtn").style.visibility = show ? "hidden" : "visible";
    if (!show) return;
    const m = $("music"), t = st.track;
    m.querySelector(".art").style.backgroundImage = t.art ? `url("${t.art}")` : "none";
    m.querySelector(".where").textContent = st.playing ? "Now playing" : "Paused";
    m.querySelector(".from").textContent = st.source ? "from " + st.source : "";
    m.querySelector(".title").textContent = t.title || "";
    m.querySelector(".artist").textContent = t.artist || "";
    m.querySelector(".pos").textContent = mmss(st.progress_ms);
    m.querySelector(".len").textContent = mmss(t.duration_ms);
    m.querySelector(".prog .fill").style.width = t.duration_ms ? (100 * st.progress_ms / t.duration_ms) + "%" : "0";
    m.querySelector(".vol .fill").style.width = (st.volume ?? 50) + "%";
    m.querySelector('[data-act="play"]').innerHTML = st.playing ? ICON.pause : ICON.play;
  }

  function renderPicker() {
    const lists = (st && st.playlists) || [];
    $("picker").querySelector(".grid").innerHTML = lists.length
      ? lists.map((p) => `<button class="pl${st.context === p.uri ? " on" : ""}" data-act="playlist" data-uri="${esc(p.uri)}" style="background-image:url('${esc(p.art)}')"><span>${esc(p.name)}</span></button>`).join("")
      : '<div class="note">No favorite playlists set yet.</div>';
  }
  function openPicker(open) {
    $("picker").hidden = !open;
    clearTimeout(pickerTimer);
    if (open) { renderPicker(); pickerTimer = setTimeout(() => openPicker(false), 30000); }
  }

  async function send(action, body) {
    try {
      const r = await fetch("/api/spotify/" + action, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body || {}) });
      st = await r.json();
    } catch (e) { console.log("spotify", e); }
    render();
  }

  $("photo").addEventListener("click", (e) => {
    const b = e.target.closest("[data-act]");
    if (!b) return;
    const act = b.dataset.act;
    if (act === "picker") return openPicker(true);
    if (act === "close") return openPicker(false);
    if (act === "playlist") { openPicker(false); return send("playlist", { uri: b.dataset.uri }); }
    if (act === "play") { if (st) st.playing = !st.playing; render(); return send(st && st.playing ? "play" : "pause"); }
    if (act === "voldown" || act === "volup") return send("volume", { change: act === "volup" ? 10 : -10 });
    send(act); // prev, next
  });

  async function poll() {
    try { st = await (await fetch("/api/spotify", { cache: "no-store" })).json(); } catch (e) { st = null; }
    render();
  }
  // Smooth progress bar between polls.
  setInterval(() => { if (st && st.playing && st.track) { st.progress_ms = Math.min(st.progress_ms + 1000, st.track.duration_ms || 0); render(); } }, 1000);
  poll(); setInterval(poll, 4000);
  window.spotifyPane = { openPicker, poll };
})();
