'use strict';

(function () {
  const canvas = document.getElementById('overlay');
  const ctx = canvas.getContext('2d');
  let latest = null, raf = 0, W = 0, H = 0;

  function resize() {
    const dpr = window.devicePixelRatio || 1;
    W = canvas.width = Math.round(window.innerWidth * dpr);
    H = canvas.height = Math.round(window.innerHeight * dpr);
    if (latest) schedule();
  }

  function hull(p) {
    const pts = [];
    for (let i = 0; i < p.length; i += 2) pts.push([p[i] * W, p[i + 1] * H]);
    pts.sort((a, b) => a[0] - b[0] || a[1] - b[1]);
    const cross = (o, a, b) => (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0]);
    const lower = [], upper = [];
    for (const q of pts) { while (lower.length >= 2 && cross(lower[lower.length - 2], lower[lower.length - 1], q) <= 0) lower.pop(); lower.push(q); }
    for (let i = pts.length - 1; i >= 0; i--) { const q = pts[i]; while (upper.length >= 2 && cross(upper[upper.length - 2], upper[upper.length - 1], q) <= 0) upper.pop(); upper.push(q); }
    upper.pop(); lower.pop();
    return lower.concat(upper);
  }

  function rgba(c, mul) { return 'rgba(' + c[0] + ',' + c[1] + ',' + c[2] + ',' + (c[3] * (mul == null ? 1 : mul)) + ')'; }

  function path(p) {
    ctx.beginPath();
    ctx.moveTo(p[0] * W, p[1] * H);
    for (let i = 2; i < p.length; i += 2) ctx.lineTo(p[i] * W, p[i + 1] * H);
  }

  function draw() {
    raf = 0;
    ctx.clearRect(0, 0, W, H);
    const d = latest;
    if (!d) return;
    const k = H / 1080;
    ctx.lineCap = 'round';
    ctx.lineJoin = 'round';
    for (const s of d.s || []) {
      if (!s.p || s.p.length < 4) continue;
      const w = Math.max(1, (s.w || 1) * k);
      path(s.p);
      ctx.strokeStyle = 'rgba(8,16,28,' + 0.35 * s.c[3] + ')';
      ctx.lineWidth = w + 2 * k;
      ctx.stroke();
      ctx.strokeStyle = rgba(s.c);
      ctx.lineWidth = w;
      ctx.stroke();
    }
    for (const f of d.f || []) {
      if (!f.p || f.p.length < 6) continue;
      const hp = hull(f.p);
      if (hp.length < 3) continue;
      ctx.beginPath();
      ctx.moveTo(hp[0][0], hp[0][1]);
      for (let i = 1; i < hp.length; i++) ctx.lineTo(hp[i][0], hp[i][1]);
      ctx.closePath();
      ctx.fillStyle = rgba(f.c);
      ctx.fill();
    }
  }

  function schedule() { if (!raf) raf = requestAnimationFrame(draw); }

  function update(p) {
    latest = p && ((p.s && p.s.length) || (p.f && p.f.length)) ? p : null;
    schedule();
  }

  window.addEventListener('resize', resize);
  resize();
  V.overlay = { update };
})();
