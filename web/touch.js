(() => {
  const canvas = document.querySelector("canvas");
  const pad = document.querySelector("#pad");
  const stick = document.querySelector("#stick");
  const held = new Map();
  const hit = document.querySelector("#hit");
  let shot;

  function charge(event) {
    // Godot retains this object until release, including a tap between ticks.
    hit.classList.remove("released");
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
    };
    hit.querySelector("small").textContent = "Swipe to aim";
    window.SMASH_HIT = shot;
  }

  function aim(event) {
    if (!shot || hit.dataset.pointer !== String(event.pointerId)) return;
    const x = event.clientX - shot.startX;
    const y = event.clientY - shot.startY;
    const length = Math.hypot(x, y);
    const strength = Math.max(0, Math.min(1, (length - 5) / (shot.radius - 5)));
    shot.x = strength * x / (length || 1);
    shot.depth = -strength * y / (length || 1);
    if (hit.classList.contains("aiming") !== (strength > 0)) {
      hit.classList.toggle("aiming", strength > 0);
      hit.querySelector("small").textContent = strength ? "Release to hit" : "Swipe to aim";
    }
    hit.style.setProperty("--direction", strength ? Math.atan2(x, -y) + "rad" : "0deg");
  }
  hit.onpointermove = aim;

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
    const x = (event.clientX - rect.left) / rect.width - .5;
    const y = (event.clientY - rect.top) / rect.height - .5;
    const distance = Math.hypot(x, y);
    const scale = 27 / Math.max(.27, distance);
    stick.firstElementChild.style.transform = `translate(${x * scale * 2}%, ${y * scale * 2}%)`;
    const codes = [];
    // Require a deliberate push to start or add a direction. A smaller
    // release threshold keeps thumb jitter from toggling a held direction.
    const previous = held.get(event.pointerId) || [];
    function axis(value, code) {
      const active = previous.includes(code);
      if (distance > (active ? .12 : .15) && Math.abs(value) > distance * (active ? .34 : .46)) {
        codes.push(code);
      }
    }
    axis(x, x > 0 ? "KeyD" : "KeyA");
    axis(y, y > 0 ? "KeyS" : "KeyW");
    change(event.pointerId, codes);
  }

  function release(id, event) {
    if (!held.has(id)) return;
    if (hit.dataset.pointer === String(id)) {
      if (event?.type === "pointerup") aim(event);
      else shot.cancelled = true;
      shot = null;
      delete hit.dataset.charge;
      hit.classList.remove("aiming", "full");
      hit.classList.toggle("released", event?.type === "pointerup");
      hit.querySelector("small").textContent = "Hold to charge";
      hit.style.removeProperty("--direction");
      hit.style.removeProperty("--power");
    }
    change(id, []);
    held.delete(id);
    const target = pad.querySelector(`[data-pointer="${id}"]`);
    if (target === stick) stick.firstElementChild.style.transform = "";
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
    if (!target || target.dataset.pointer) return;
    event.preventDefault();
    canvas.focus({preventScroll: true});
    target.setPointerCapture(event.pointerId);
    target.dataset.pointer = event.pointerId;
    if (target === hit) charge(event);
    if (target === stick) move(event);
    else change(event.pointerId, [target.dataset.key]);
  };
  stick.onpointermove = event => {
    if (stick.hasPointerCapture(event.pointerId)) move(event);
  };
  pad.onlostpointercapture = pad.onpointerup = pad.onpointercancel = event => release(event.pointerId, event);
  matchMedia("(orientation: portrait)").addEventListener("change", reset);
  window.addEventListener("blur", reset);
  document.addEventListener("visibilitychange", reset);
  document.addEventListener("fullscreenchange", reset);
  Object.defineProperty(window, "SMASH_MENU", {set(visible) {
    pad.classList.toggle("playing", !visible);
    queueMicrotask(reset);
  }});
})();
