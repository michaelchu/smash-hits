(() => {
  const canvas = document.querySelector("canvas");
  const pad = document.querySelector("#pad");
  const stick = document.querySelector("#stick");
  const held = new Map();
  const hit = document.querySelector("#hit");
  let shot;
  let last;
  let fade;

  function steer(aiming) {
    stick.classList.toggle("aiming", aiming);
    stick.firstElementChild.textContent = aiming ? "Aim" : "Move";
  }

  // Name the stroke above the thumb. The button itself always reads Hit.
  function caption(stroke) {
    clearTimeout(fade);
    if (stroke) {
      hit.querySelector("b").textContent = stroke;
      hit.dataset.stroke = stroke;
    } else delete hit.dataset.stroke;
  }

  // A quick flick is over before its name can be read. The game can also still
  // rename the shot from its final swipe.
  function linger(stroke) {
    if (stroke) caption(stroke);
    clearTimeout(fade);
    fade = setTimeout(() => {
      last = null;
      caption("");
    }, 350);
  }

  function charge(event) {
    // Godot retains this object until release, including a tap between ticks.
    hit.classList.remove("released");
    caption("");
    last = null;
    shot = {
      startX: event.clientX, startY: event.clientY, radius: hit.offsetWidth * .34,
      x: 0, depth: 0, cancelled: false,
      set power(value) {
        if (this !== shot || value === this.lastPower) return;
        this.lastPower = value;
        hit.style.setProperty("--power", value * 100);
        const phase = value >= .95 ? "red" : value >= .7 ? "orange" : value >= .4 ? "yellow" : "mint";
        if (hit.dataset.charge !== phase) hit.dataset.charge = phase;
        hit.classList.toggle("full", value >= 1);
      },
      // Godot names the stroke this press will play, such as Smash.
      set stroke(value) {
        if (this === shot) caption(value);
        else if (this === last && value) linger(value);
      },
      // The stick aims only while the game says the feet are planted.
      set steering(value) {
        if (this === shot) steer(value);
      },
    };
    window.SMASH_HIT = shot;
  }

  function swipe(event) {
    if (!shot || hit.dataset.pointer !== String(event.pointerId)) return;
    const x = event.clientX - shot.startX;
    const y = event.clientY - shot.startY;
    // Send the raw drag. The game decides which stroke it asks for.
    shot.x = x / shot.radius;
    shot.depth = -y / shot.radius;
    const moved = Math.hypot(x, y) > 5;
    hit.classList.toggle("swiping", moved);
    hit.style.setProperty("--direction", moved ? Math.atan2(x, -y) + "rad" : "0deg");
  }
  hit.onpointermove = swipe;

  // Send the same physical keys as a keyboard to Godot's canvas listener.
  function key(code, down) {
    const key = code === "Space" ? " " : code.startsWith("Key") ? code.slice(3).toLowerCase() : code;
    canvas.dispatchEvent(new KeyboardEvent(down ? "keydown" : "keyup",
      {key, code, bubbles: true, cancelable: true}));
  }

  function change(id, codes) {
    const previous = held.get(id) || [];
    for (const code of previous) if (!codes.includes(code)) key(code, false);
    for (const code of codes) if (!previous.includes(code)) key(code, true);
    held.set(id, codes);
  }

  function move(event) {
    const rect = stick.getBoundingClientRect();
    const x = 2 * (event.clientX - rect.left) / rect.width - 1;
    const y = 2 * (event.clientY - rect.top) / rect.height - 1;
    const radius = Math.max(1, Math.hypot(x, y));
    window.SMASH_MOVE = { x: x / radius, y: y / radius };
    stick.firstElementChild.style.transform = `translate(${x * 45 / radius}%, ${y * 45 / radius}%)`;
  }

  function release(id, event) {
    if (!held.has(id)) return;
    if (hit.dataset.pointer === String(id)) {
      if (event?.type === "pointerup") swipe(event);
      else shot.cancelled = true;
      last = event?.type === "pointerup" ? shot : null;
      shot = null;
      delete hit.dataset.charge;
      hit.classList.remove("swiping", "full");
      hit.classList.toggle("released", event?.type === "pointerup");
      if (last) linger();
      else caption("");
      steer(false);
      hit.style.removeProperty("--direction");
      hit.style.removeProperty("--power");
    }
    change(id, []);
    held.delete(id);
    const target = pad.querySelector(`[data-pointer="${id}"]`);
    if (target === stick) {
      window.SMASH_MOVE = null;
      stick.firstElementChild.style.transform = "";
    }
    if (target) delete target.dataset.pointer;
  }
  const tools = document.querySelector("#match-tools");
  const toggle = document.querySelector("#match-toggle");
  const actions = document.querySelector("#match-actions");

  function showOptions(open) {
    actions.hidden = !open;
    toggle.setAttribute("aria-expanded", String(open));
  }
  toggle.onclick = () => showOptions(actions.hidden);
  actions.onclick = event => {
    const button = event.target.closest("button[data-key]");
    if (!button) return;
    showOptions(false);
    canvas.focus({preventScroll: true});
    key(button.dataset.key, true);
    key(button.dataset.key, false);
  };
  document.addEventListener("pointerdown", event => {
    if (!actions.hidden && !tools.contains(event.target)) showOptions(false);
  }, true);
  document.addEventListener("keydown", event => {
    if (actions.hidden || event.key !== "Escape") return;
    event.preventDefault();
    event.stopImmediatePropagation();
    showOptions(false);
    toggle.focus({preventScroll: true});
  }, true);

  function reset() {
    showOptions(false);
    for (const id of held.keys()) release(id);
  }
  pad.oncontextmenu = event => event.preventDefault();
  pad.onpointerdown = event => {
    const target = event.target.closest(".thumb");
    if (!target) return;
    const previous = target.dataset.pointer;
    // A second finger on Hit must not cancel a live charge. Otherwise the new
    // thumb takes over, since the browser can lose the old one's release.
    if (previous && target === hit && !event.isPrimary) return;
    if (previous) release(Number(previous));
    event.preventDefault();
    canvas.focus({preventScroll: true});
    target.setPointerCapture(event.pointerId);
    target.dataset.pointer = event.pointerId;
    if (target === hit) charge(event);
    if (target === stick) {
      held.set(event.pointerId, []);
      move(event);
    } else change(event.pointerId, [target.dataset.key]);
  };
  stick.onpointermove = event => {
    if (stick.dataset.pointer === String(event.pointerId)) move(event);
  };
  pad.onlostpointercapture = pad.onpointerup = pad.onpointercancel = event => release(event.pointerId, event);
  // Every touch event lists the fingers still down. Let go of a control whose
  // finger has gone without a pointerup, so it cannot stay stuck at its edge.
  function reconcile(event) {
    const touched = [...event.touches].map(touch => touch.target.closest?.(".thumb"));
    for (const target of [stick, hit]) {
      const id = target.dataset.pointer;
      if (!id || touched.includes(target)) continue;
      // Let a normal pointerup arrive first, or it would count as a cancelled shot.
      setTimeout(() => { if (target.dataset.pointer === id) release(Number(id)); });
    }
  }
  for (const type of ["touchstart", "touchend", "touchcancel"]) {
    document.addEventListener(type, reconcile, {capture: true, passive: true});
  }
  matchMedia("(orientation: portrait)").addEventListener("change", reset);
  window.addEventListener("blur", reset);
  document.addEventListener("visibilitychange", reset);
  document.addEventListener("fullscreenchange", reset);
  Object.defineProperty(window, "SMASH_MENU", {set(visible) {
    pad.classList.toggle("playing", !visible);
    queueMicrotask(reset);
  }});
})();
