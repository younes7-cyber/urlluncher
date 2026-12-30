/// Tap gestures for web players: 1 tap play/pause, 2 taps left -10 s,
/// 2 taps right +10 s. Injected in every frame, because players usually
/// live inside an iframe.
const String videoGestureScript = r'''
(function() {
  if (window.__urlluncherGestures) return;
  window.__urlluncherGestures = true;

  let start = null;
  let timer = null;
  let lastLeft = null;

  // The video under the finger, even when an overlay covers it.
  function videoAt(x, y) {
    return Array.from(document.querySelectorAll('video')).find(v => {
      const r = v.getBoundingClientRect();
      // The bottom 60px are left to the player's seek bar and buttons.
      return r.width > 150 && r.height > 80 &&
             x >= r.left && x <= r.right &&
             y >= r.top && y <= r.bottom - 60;
    });
  }

  function isControl(el) {
    return !!(el && el.closest && el.closest(
        'button, a, input, select, [role="button"], [role="slider"]'));
  }

  function feedback(video, left) {
    const r = video.getBoundingClientRect();
    const box = document.createElement('div');
    box.textContent = left ? '\u23EA -10 s' : '+10 s \u23E9';
    box.style.cssText = 'position:fixed;z-index:2147483647;' +
        'pointer-events:none;color:#fff;background:rgba(0,0,0,.6);' +
        'padding:8px 14px;border-radius:20px;font:16px sans-serif;' +
        'transform:translate(-50%,-50%);';
    box.style.left = (r.left + r.width * (left ? 0.2 : 0.8)) + 'px';
    box.style.top = (r.top + r.height / 2) + 'px';
    (document.fullscreenElement || document.documentElement).appendChild(box);
    setTimeout(() => box.remove(), 600);
  }

  window.addEventListener('touchstart', e => {
    start = e.touches.length === 1
        ? { x: e.touches[0].clientX, y: e.touches[0].clientY, t: Date.now() }
        : null;
  }, { capture: true, passive: true });

  window.addEventListener('touchend', e => {
    const s = start;
    start = null;
    if (!s || isControl(e.target)) return;
    const p = e.changedTouches[0];
    // Ignore swipes and long presses.
    if (Math.hypot(p.clientX - s.x, p.clientY - s.y) > 18) return;
    if (Date.now() - s.t > 500) return;

    const video = videoAt(p.clientX, p.clientY);
    // Before the first play, let the site start its player itself.
    if (!video || (video.paused && video.currentTime === 0)) return;

    // Stops the site's own click, which would toggle pause a second time.
    e.preventDefault();
    e.stopImmediatePropagation();

    const r = video.getBoundingClientRect();
    const left = p.clientX < r.left + r.width / 2;

    if (timer) {
      clearTimeout(timer);
      timer = null;
      if (left === lastLeft) {
        let t = video.currentTime + (left ? -10 : 10);
        if (isFinite(video.duration)) t = Math.min(t, video.duration);
        video.currentTime = Math.max(0, t);
        feedback(video, left);
        return;
      }
    }

    lastLeft = left;
    timer = setTimeout(() => {
      timer = null;
      if (video.paused) {
        video.play();
      } else {
        video.pause();
      }
    }, 280);
  }, { capture: true, passive: false });
})();
''';
