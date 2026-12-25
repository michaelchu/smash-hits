(() => {
  "use strict";

  const byId = (id) => document.getElementById(id);
  const invited = document.documentElement.classList.contains("invited");
  const stage = byId("stage");
  const canvas = byId("canvas");
  const cover = byId("cover");
  const controls = byId("controls");
  const progress = byId("progress");
  let running = false;
  let stopped = false;

  // Godot reads the backing size on each frame with canvasResizePolicy 0.
  // Match the screen's own pixels so text stays sharp, up to about 5 megapixels.
  // Godot renders the 3D court at a lower scale within this canvas.
  const PIXEL_LIMIT = 2880 * 1800;
  const SIDE_LIMIT = 4096;
  let resized = true;
  let density = 0;
  function resizeCourt() {
    // Browser zoom and moving between monitors can change only the density.
    if (!resized && density === devicePixelRatio) return;
    const {width, height} = canvas.getBoundingClientRect();
    if (!width || !height) return;
    resized = false;
    density = devicePixelRatio;
    const scale = Math.min(density, Math.sqrt(PIXEL_LIMIT / (width * height)),
      SIDE_LIMIT / Math.max(width, height));
    const w = Math.round(width * scale);
    const h = Math.round(height * scale);
    if (canvas.width !== w) canvas.width = w;
    if (canvas.height !== h) canvas.height = h;
  }
  new ResizeObserver(() => { resized = true; }).observe(canvas);

  // Changing the backing size erases the canvas. Observers run after Godot
  // draws, so resizing there would paint an empty frame. This loop starts
  // before the engine's and keeps its place ahead of it, so Godot redraws at
  // the new size within the same frame.
  function beforeDraw() {
    resizeCourt();
    requestAnimationFrame(beforeDraw);
  }

  function focusCourt() {
    if (controls.open) return;
    if (!byId("unavailable").hidden) {
      byId("home").focus({ preventScroll: true });
      return;
    }
    if (running || stopped) (running ? canvas : byId("retry")).focus({ preventScroll: true });
  }

  function stop(title, reason) {
    stopped = true;
    running = false;
    canvas.tabIndex = -1;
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
    if (invited) byId("state").textContent = "Joining room…";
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
      beforeDraw();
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

  const mobile = matchMedia("(pointer: coarse)");
  async function lockLandscape() {
    if (!mobile.matches || !screen.orientation?.lock) return;
    try {
      await screen.orientation.lock("landscape");
    } catch {
      // Safari and some embedded browsers rely on the portrait notice instead.
    }
  }

  // Loading is automatic. Native fullscreen must wait for user activation.
  async function firstInteraction(event) {
    if (event.type === "pointerup" && event.target !== canvas && !byId("rotate").contains(event.target)) return;
    if (event.type === "keydown" && (event.key === "Escape" || event.ctrlKey || event.metaKey)) return;
    stage.removeEventListener("pointerup", firstInteraction, true);
    canvas.removeEventListener("keydown", firstInteraction, true);
    if (document.fullscreenEnabled && !document.fullscreenElement) {
      try {
        await stage.requestFullscreen();
      } catch {
        // The stage already fills the browser window.
      }
    }
    lockLandscape();
  }
  stage.addEventListener("pointerup", firstInteraction, true);
  canvas.addEventListener("keydown", firstInteraction, true);
  document.addEventListener("fullscreenchange", focusCourt);
  lockLandscape();
  start();
})();
