(() => {
  "use strict";

  const byId = (id) => document.getElementById(id);
  const invited = document.documentElement.classList.contains("invited");
  const stage = byId("stage");
  const canvas = byId("canvas");
  const play = byId("play");
  const cover = byId("cover");
  const controls = byId("controls");
  const progress = byId("progress");
  let running = false;
  let stopped = false;

  // Godot reads the backing size on each frame with canvasResizePolicy 0.
  // Preserve the original pixel budget while matching the available rectangle.
  function resizeCourt() {
    const {width, height} = canvas.getBoundingClientRect();
    if (!width || !height) return;
    const scale = Math.min(Math.sqrt(1280 * 800 / (width * height)), 2048 / Math.max(width, height));
    const w = Math.round(width * scale);
    const h = Math.round(height * scale);
    if (canvas.width !== w) canvas.width = w;
    if (canvas.height !== h) canvas.height = h;
  }
  new ResizeObserver(resizeCourt).observe(canvas);

  function focusCourt() {
    if (controls.open) return;
    if (!byId("unavailable").hidden) {
      byId("home").focus({ preventScroll: true });
      return;
    }
    (running ? canvas : stopped ? byId("retry") : play).focus({ preventScroll: true });
  }

  function stop(title, reason) {
    stopped = true;
    running = false;
    canvas.tabIndex = -1;
    byId("intro").hidden = true;
    byId("loading").hidden = true;
    byId("issue").textContent = title;
    byId("reason").textContent = reason;
    byId("error").hidden = false;
    cover.hidden = false;
    focusCourt();
  }

  function showProgress(current, total) {
    if (total > 0) {
      progress.value = current / total;
    } else {
      progress.removeAttribute("value");
    }
    if (invited) return;
    byId("state").textContent = total > 0 && current >= total ? "Opening court…" : "Loading game…";
  }

  async function resolveInvite() {
    if (!location.pathname.startsWith("/join/")) return location.hash;
    const code = location.pathname.slice(6).toUpperCase();
    if (!/^[A-HJ-NP-Z2-9]{6}$/.test(code)) return "";
    const result = await fetch("/invites/" + code, { cache: "no-store" });
    if (result.status === 404) return "";
    if (!result.ok) throw new Error("Room lookup failed");
    return "#join/" + await result.text() + "/" + code;
  }

  async function start() {
    // Native fullscreen needs the Play gesture. Invite links start automatically.
    if (invited) expandWindow(true);
    else enterFullscreen();
    byId("intro").hidden = true;
    play.disabled = true;
    play.hidden = true;
    if (!invited) byId("state").textContent = "Loading game…";
    if (invited) {
      try {
        window.SMASH_INVITE = await resolveInvite();
      } catch {
        stop("Couldn’t check this invite", "Check your connection and try again.");
        return;
      }
      if (!window.SMASH_INVITE) {
        document.title = "Invite unavailable · Smash Hits";
        byId("loading").hidden = true;
        byId("unavailable").hidden = false;
        focusCourt();
        return;
      }
    }
    try {
      if (typeof Engine === "undefined" || !window.SMASH_CONFIG) {
        throw new Error("Missing Godot runtime or game configuration.");
      }
      const missing = Engine.getMissingFeatures({ threads: false });
      if (missing.length) {
        stop("Browser support needed", "Try a recent desktop browser with " + missing.join(", ") + " enabled.");
        return;
      }
      resizeCourt();
      const engine = new Engine(window.SMASH_CONFIG);
      await engine.startGame({
        canvas,
        canvasResizePolicy: 0,
        focusCanvas: false,
        onProgress: showProgress,
        onExit: (code) => stop(code ? "Game stopped" : "Game closed", "Reload the page to play again."),
      });
      if (stopped) return;
      running = true;
      cover.hidden = true;
      window.dispatchEvent(new Event("court-ready"));
      canvas.tabIndex = 0;
      focusCourt();
    } catch (error) {
      console.error("Smash Hits failed to start", error);
      stop("Couldn’t load the game", "Check your connection and reload. If this persists, try a recent browser with WebGL 2 enabled.");
    }
  }

  if (invited) {
    start();
  } else {
    play.addEventListener("click", start, { once: true });
  }
  byId("retry").addEventListener("click", () => location.reload());
  canvas.addEventListener("contextmenu", (event) => event.preventDefault());
  canvas.addEventListener("pointerdown", focusCourt);
  canvas.addEventListener("webglcontextlost", (event) => {
    event.preventDefault();
    stop("Graphics interrupted", "Reload to return to the court.");
  });

  byId("help").addEventListener("click", () => controls.showModal());
  controls.addEventListener("close", focusCourt);
  controls.addEventListener("click", (event) => {
    if (event.target !== controls) return;
    const box = controls.getBoundingClientRect();
    if (event.clientX < box.left || event.clientX > box.right ||
        event.clientY < box.top || event.clientY > box.bottom) controls.close();
  });

  // Embedded players and some mobile browsers disallow native fullscreen.
  function expandWindow(enable) {
    stage.classList.toggle("expanded", enable);
    focusCourt();
  }

  async function enterFullscreen() {
    try {
      if (document.fullscreenEnabled && stage.requestFullscreen) {
        await stage.requestFullscreen();
        return;
      }
    } catch {
      // A surrounding iframe may still reject a supported fullscreen request.
    }
    expandWindow(true);
  }
  document.addEventListener("keydown", (event) => {
    if (stage.classList.contains("expanded") && event.key === "Escape") {
      event.preventDefault();
      event.stopPropagation();
      expandWindow(false);
    }
  }, true);
  document.addEventListener("fullscreenchange", focusCourt);
})();
