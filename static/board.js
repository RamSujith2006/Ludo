/* Board geometry for Ludo (2-10 players).
 *
 * Three visual layouts:
 *   - Classic square cross (4 players, seg=13, L=52)
 *   - Hexagonal / polygon   (5-6 players)
 *   - Circular              (2-3 and 7-10 players)
 *
 * Pure functions with no DOM access so the layout can be unit-tested in Node.
 * Coordinates live in a 1000x1000 viewBox centred on (0, 0).
 */
(function (root, factory) {
  if (typeof module === 'object' && module.exports) module.exports = factory();
  else root.LudoBoard = factory();
})(typeof self !== 'undefined' ? self : this, function () {
  'use strict';

  const COLORS = ['#e5484d', '#3b82f6', '#22a559', '#f5b301', '#8e4ec6',
    '#f76b15', '#06b6d4', '#ec4899', '#8b5e3c', '#475569'];
  const INK = ['#ffffff', '#ffffff', '#ffffff', '#2b2100', '#ffffff',
    '#ffffff', '#00323d', '#ffffff', '#ffffff', '#ffffff'];
  const NAMES = ['Red', 'Blue', 'Green', 'Yellow', 'Purple',
    'Orange', 'Cyan', 'Pink', 'Brown', 'Slate'];

  const R = 322;            // ring radius (circular)
  const HUB = 72;           // centre hub radius
  const YARD_DIST = R + 92;
  const YARD_R = 66;
  const LANE = 4;

  const clamp = (v, lo, hi) => Math.min(hi, Math.max(lo, v));
  const cellAngle = (c, L) => (2 * Math.PI * c) / L - Math.PI / 2;
  const polar = (r, a) => ({ x: r * Math.cos(a), y: r * Math.sin(a) });

  function yardSlots(k) {
    switch (k) {
      case 1: return [[0, -8]];
      case 2: return [[-20, -8], [20, -8]];
      case 3: return [[-20, -24], [20, -24], [0, 6]];
      default: return [[-20, -24], [20, -24], [-20, 6], [20, 6]];
    }
  }
  function shorten(s, max) {
    s = String(s);
    return s.length > max ? s.slice(0, max - 1) + '\u2026' : s;
  }
  function escapeXml(s) {
    return String(s).replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  }

  // ========================= CIRCULAR LAYOUT (2-3, 7-10 players) =========================

  function layoutCircular(n, seg, k) {
    const L = seg * n, HOME = L + LANE;
    const spacing = (2 * Math.PI * R) / L;
    const cr = clamp(spacing * 0.42, 8, 20);
    const tr = Math.min(17, cr * 0.95);
    const ring = [];
    for (let c = 0; c < L; c++) ring.push(Object.assign({ a: cellAngle(c, L) }, polar(R, cellAngle(c, L))));
    const laneStep = (R - HUB - 30) / LANE;
    const lane = [], hub = [], yard = [], yardCenter = [], laneAngle = [];
    for (let s = 0; s < n; s++) {
      const entrance = (s * seg - 1 + L) % L;
      const la = cellAngle(entrance, L);
      laneAngle.push(la);
      lane.push(Array.from({ length: LANE }, (_, j) => polar(R - laneStep * (j + 1), la)));
      hub.push(Array.from({ length: k }, (_, t) => polar(28 + t * 12, la)));
      const ya = cellAngle(s * seg + (seg - 1) / 2, L);
      const yc = polar(YARD_DIST, ya);
      yardCenter.push(yc);
      yard.push(yardSlots(k).map(([dx, dy]) => ({ x: yc.x + dx, y: yc.y + dy })));
    }
    function tokenXY(seat, p, t) {
      if (p < 0) return yard[seat][t];
      if (p < L) return ring[(seat * seg + p) % L];
      if (p < HOME) return lane[seat][p - L];
      return hub[seat][t];
    }
    return {
      n, seg, k, L, HOME, cr, tr, spacing, ring, lane, hub, yard,
      yardCenter, laneAngle, laneStep, tokenXY, boardType: 'circular'
    };
  }

  function staticSvgCircular(B, players) {
    const out = [];
    const f = v => v.toFixed(1);
    const { n, seg, L, cr, ring, lane, yardCenter, laneAngle } = B;
    const safeOff = B.safe || [0, Math.floor((seg * 5) / 8)];

    out.push('<defs><radialGradient id="felt" cx="50%" cy="45%" r="60%">' +
      '<stop offset="0" stop-color="#fffaf0"/><stop offset="1" stop-color="#f4ead2"/></radialGradient></defs>');
    out.push('<circle r="492" fill="url(#felt)" stroke="#d9c9a1" stroke-width="4"/>');
    out.push(`<circle r="${R}" fill="none" stroke="#e9dcbc" stroke-width="${f(cr * 2 + 12)}"/>`);

    // hub wedges
    for (let s = 0; s < n; s++) {
      const half = Math.PI / n;
      const a0 = laneAngle[s] - half, a1 = laneAngle[s] + half;
      const p0 = polar(HUB, a0), p1 = polar(HUB, a1);
      const large = n === 2 ? 1 : 0;
      const d = n === 2
        ? `M0 0 L${f(p0.x)} ${f(p0.y)} A${HUB} ${HUB} 0 ${large} 1 ${f(p1.x)} ${f(p1.y)} Z`
        : `M0 0 L${f(p0.x)} ${f(p0.y)} A${HUB} ${HUB} 0 0 1 ${f(p1.x)} ${f(p1.y)} Z`;
      out.push(`<path d="${d}" fill="${COLORS[s]}" opacity="0.9" stroke="#fffaf0" stroke-width="3"/>`);
    }
    out.push(`<circle r="${HUB}" fill="none" stroke="#fffaf0" stroke-width="5"/>`);
    out.push('<circle r="20" fill="#fffaf0" stroke="#d9c9a1" stroke-width="2"/>');
    out.push('<text y="1" text-anchor="middle" dominant-baseline="central" font-size="22">&#127922;</text>');

    // lane beds + lane cells
    for (let s = 0; s < n; s++) {
      const e = ring[(s * seg - 1 + L) % L];
      const end = lane[s][LANE - 1];
      out.push(`<line x1="${f(e.x)}" y1="${f(e.y)}" x2="${f(end.x)}" y2="${f(end.y)}" ` +
        `stroke="${COLORS[s]}" stroke-opacity="0.28" stroke-width="${f(cr * 2 + 6)}" stroke-linecap="round"/>`);
      for (const q of lane[s]) {
        out.push(`<circle cx="${f(q.x)}" cy="${f(q.y)}" r="${f(cr)}" fill="${COLORS[s]}" fill-opacity="0.55" stroke="${COLORS[s]}" stroke-width="2"/>`);
      }
    }

    // ring cells
    for (let c = 0; c < L; c++) {
      const q = ring[c];
      const owner = c % seg === 0 ? c / seg : -1;
      const star = safeOff.includes(c % seg);
      const fill = owner >= 0 ? COLORS[owner] : '#fffdf6';
      const stroke = owner >= 0 ? '#ffffff' : '#c9b98d';
      out.push(`<circle cx="${f(q.x)}" cy="${f(q.y)}" r="${f(cr)}" fill="${fill}" stroke="${stroke}" stroke-width="2.5"/>`);
      if (star) {
        const ink = owner >= 0 ? INK[owner] : '#c9a227';
        out.push(`<text x="${f(q.x)}" y="${f(q.y + 1)}" text-anchor="middle" dominant-baseline="central" font-size="${f(cr * 1.25)}" fill="${ink}" opacity="0.9" pointer-events="none">&#9733;</text>`);
      }
    }

    // yards
    for (let s = 0; s < n; s++) {
      const y = yardCenter[s];
      out.push(`<g id="yard-${s}" class="yard">` +
        `<circle class="yard-ring" cx="${f(y.x)}" cy="${f(y.y)}" r="${YARD_R + 6}" fill="none" stroke="${COLORS[s]}" stroke-width="0"/>` +
        `<circle cx="${f(y.x)}" cy="${f(y.y)}" r="${YARD_R}" fill="${COLORS[s]}" fill-opacity="0.22" stroke="${COLORS[s]}" stroke-width="4"/>` +
        B.yard[s].map(q => `<circle cx="${f(q.x)}" cy="${f(q.y)}" r="${f(B.tr + 3)}" fill="#fffaf0" fill-opacity="0.75" stroke="${COLORS[s]}" stroke-opacity="0.5" stroke-width="2"/>`).join('') +
        `<text class="yard-name" x="${f(y.x)}" y="${f(y.y + 46)}" text-anchor="middle" dominant-baseline="central" font-size="15" font-weight="700" fill="#3a2f12">${escapeXml(shorten(players && players[s] ? players[s].name : NAMES[s], 11))}</text>` +
        '</g>');
    }
    return out.join('');
  }

  // ========================= CLASSIC SQUARE LAYOUT (4 players) =========================

  const CC = 60; // cell size

  function cxy(row, col) { return { x: (col - 7) * CC, y: (row - 7) * CC }; }

  // 52 ring cells clockwise on 15x15 grid
  const RG = [
    [6, 1], [6, 2], [6, 3], [6, 4], [6, 5],
    [5, 6], [4, 6], [3, 6], [2, 6], [1, 6], [0, 6],
    [0, 7],
    [0, 8], [1, 8], [2, 8], [3, 8], [4, 8], [5, 8],
    [6, 9], [6, 10], [6, 11], [6, 12], [6, 13], [6, 14],
    [7, 14],
    [8, 14], [8, 13], [8, 12], [8, 11], [8, 10], [8, 9],
    [9, 8], [10, 8], [11, 8], [12, 8], [13, 8], [14, 8],
    [14, 7],
    [14, 6], [13, 6], [12, 6], [11, 6], [10, 6], [9, 6],
    [8, 5], [8, 4], [8, 3], [8, 2], [8, 1], [8, 0],
    [7, 0],
    [6, 0]
  ];

  // 5 home-lane cells per seat on the classic 15x15 grid, moving toward centre
  const LG = [
    [[7, 1], [7, 2], [7, 3], [7, 4], [7, 5]],
    [[1, 7], [2, 7], [3, 7], [4, 7], [5, 7]],
    [[7, 13], [7, 12], [7, 11], [7, 10], [7, 9]],
    [[13, 7], [12, 7], [11, 7], [10, 7], [9, 7]]
  ];

  // cells inside the 3x3 centre hub adjacent to each lane (covered by hub triangles)
  const CENTER_ADJ = [
    [7, 6], [6, 7], [7, 8], [8, 7]
  ];

  function classicYardSlots(k) {
    switch (k) {
      case 1: return [[0, 0]];
      case 2: return [[-48, 0], [48, 0]];
      case 3: return [[-48, -34], [48, -34], [0, 34]];
      default: return [[-48, -48], [48, -48], [-48, 48], [48, 48]];
    }
  }

  function classicSlots(n) {
    if (n === 2) return [0, 2];
    if (n === 3) return [0, 1, 2];
    return [0, 1, 2, 3];
  }

  const CLASSIC_COLORS = ['#16a34a', '#facc15', '#2563eb', '#ef4444'];
  const CLASSIC_INK = ['#ffffff', '#2b2100', '#ffffff', '#ffffff'];
  const CLASSIC_NAMES = ['Green', 'Yellow', 'Blue', 'Red'];

  function layoutClassic(n, seg, k, slots) {
    const activeSlots = Array.isArray(slots) && slots.length === n ? slots : classicSlots(n);
    const L = seg * 4, ringLen = L - 1, laneLen = 5, HOME = ringLen + laneLen;
    const cr = 24, tr = 18;
    const ring = RG.map(([r, c]) => cxy(r, c));
    const lane = [], hub = [], yard = [], yardCenter = [], laneAngle = [];
    const colors = [], ink = [], names = [];
    const ycGrid = [[2.5, 2.5], [2.5, 11.5], [11.5, 11.5], [11.5, 2.5]];

    for (let s = 0; s < n; s++) {
      const slot = activeSlots[s];
      lane.push(LG[slot].map(([r, c]) => cxy(r, c)));
      const le = cxy(LG[slot][laneLen - 1][0], LG[slot][laneLen - 1][1]);
      const la = Math.atan2(le.y, le.x);
      laneAngle.push(la);
      hub.push(Array.from({ length: k }, (_, t) => ({
        x: Math.cos(la) * (38 + t * 10), y: Math.sin(la) * (38 + t * 10)
      })));
      const yc = cxy(ycGrid[slot][0], ycGrid[slot][1]);
      yardCenter.push(yc);
      yard.push(classicYardSlots(k).map(([dx, dy]) => ({ x: yc.x + dx, y: yc.y + dy })));
      colors.push(CLASSIC_COLORS[slot]);
      ink.push(CLASSIC_INK[slot]);
      names.push(CLASSIC_NAMES[slot]);
    }
    function tokenXY(seat, p, t) {
      if (p < 0) return yard[seat][t];
      if (p < ringLen) return ring[(activeSlots[seat] * seg + p) % L];
      if (p < HOME) return lane[seat][p - ringLen];
      return hub[seat][t];
    }
    return {
      n, seg, k, L, ringLen, laneLen, HOME, slots: activeSlots, cr, tr, spacing: CC, ring, lane, hub, yard,
      yardCenter, laneAngle, laneStep: CC, tokenXY,
      colors, ink, names, boardType: 'classic', viewBox: '-460 -460 920 920'
    };
  }

  function staticSvgClassic(B, players) {
    const out = [];
    const f = v => v.toFixed(1);
    const { k, seg, L, laneLen, slots } = B;
    const C = CC;
    const safeOff = B.safe || [0, Math.floor((seg * 5) / 8)];
    const H = 7.5 * C;   // 450
    const aW = 3 * C;    // 180 (arm width)
    const aL = 6 * C;    // 360 (arm length)
    const yS = 6 * C;    // 360 (yard size)

    // board background
    out.push(`<rect x="${f(-H - 8)}" y="${f(-H - 8)}" width="${f(2 * H + 16)}" height="${f(2 * H + 16)}" rx="12" fill="#ffffff" stroke="#1e293b" stroke-width="5"/>`);

    // cross path background
    out.push(`<rect x="${f(-aW / 2)}" y="${f(-H)}" width="${f(aW)}" height="${f(aL)}" fill="#ffffff"/>`);
    out.push(`<rect x="${f(aW / 2)}" y="${f(-aW / 2)}" width="${f(aL)}" height="${f(aW)}" fill="#ffffff"/>`);
    out.push(`<rect x="${f(-aW / 2)}" y="${f(aW / 2)}" width="${f(aW)}" height="${f(aL)}" fill="#ffffff"/>`);
    out.push(`<rect x="${f(-H)}" y="${f(-aW / 2)}" width="${f(aL)}" height="${f(aW)}" fill="#ffffff"/>`);
    out.push(`<rect x="${f(-aW / 2)}" y="${f(-aW / 2)}" width="${f(aW)}" height="${f(aW)}" fill="#ffffff"/>`);

    // yard areas (Green TL, Yellow TR, Blue BR, Red BL; unused corners dimmed)
    const yardCorners = [[-H, -H], [aW / 2, -H], [aW / 2, aW / 2], [-H, aW / 2]];
    const ycGrid = [[2.5, 2.5], [2.5, 11.5], [11.5, 11.5], [11.5, 2.5]];
    const emptySlots = classicYardSlots(k);
    for (let corner = 0; corner < 4; corner++) {
      const seat = slots.indexOf(corner);
      const [yx, yy] = yardCorners[corner];
      const yc = seat >= 0 ? B.yardCenter[seat] : cxy(ycGrid[corner][0], ycGrid[corner][1]);
      const col = CLASSIC_COLORS[corner];
      const ins = 54;
      if (seat >= 0) {
        out.push(`<g id="yard-${seat}" class="yard">`);
        out.push(`<rect class="yard-ring" x="${f(yx)}" y="${f(yy)}" width="${f(yS)}" height="${f(yS)}" fill="${col}" stroke="#1e293b" stroke-width="2.5"/>`);
        out.push(`<rect x="${f(yx + ins)}" y="${f(yy + ins)}" width="${f(yS - 2 * ins)}" height="${f(yS - 2 * ins)}" fill="#ffffff" stroke="#1e293b" stroke-width="2.5"/>`);
        for (const q of B.yard[seat]) {
          out.push(`<circle cx="${f(q.x)}" cy="${f(q.y)}" r="${f(B.tr + 6)}" fill="${col}" stroke="#1e293b" stroke-width="2"/>`);
        }
        const nm = players && players[seat] ? players[seat].name : CLASSIC_NAMES[corner];
        const rot = B.rotDeg || 0;
        out.push(`<g transform="translate(${f(yc.x)},${f(yc.y)}) rotate(${f(-rot)})">`);
        out.push(`<rect x="-62" y="${f(yS / 2 - 26)}" width="124" height="22" rx="11" fill="#0f172a" fill-opacity="0.82"/>`);
        out.push(`<text class="yard-name" x="0" y="${f(yS / 2 - 15)}" text-anchor="middle" dominant-baseline="central" font-size="13" font-weight="800" fill="#ffffff">${escapeXml(shorten(nm, 14))}</text>`);
        out.push('</g>');
        out.push('</g>');
      } else {
        out.push('<g class="yard yard-empty" opacity="0.42">');
        out.push(`<rect x="${f(yx)}" y="${f(yy)}" width="${f(yS)}" height="${f(yS)}" fill="${col}" stroke="#1e293b" stroke-width="2.5"/>`);
        out.push(`<rect x="${f(yx + ins)}" y="${f(yy + ins)}" width="${f(yS - 2 * ins)}" height="${f(yS - 2 * ins)}" fill="#ffffff" stroke="#1e293b" stroke-width="2.5"/>`);
        for (const [dx, dy] of emptySlots) {
          out.push(`<circle cx="${f(yc.x + dx)}" cy="${f(yc.y + dy)}" r="${f(B.tr + 6)}" fill="${col}" stroke="#1e293b" stroke-width="2"/>`);
        }
        out.push('</g>');
      }
    }

    // home-lane cells (all 4 arms, 5 solid colored cells each)
    for (let corner = 0; corner < 4; corner++) {
      for (let j = 0; j < laneLen; j++) {
        const p = cxy(LG[corner][j][0], LG[corner][j][1]);
        out.push(`<rect x="${f(p.x - C / 2)}" y="${f(p.y - C / 2)}" width="${C}" height="${C}" fill="${CLASSIC_COLORS[corner]}" stroke="#1e293b" stroke-width="1.6"/>`);
      }
    }

    // ring cells
    for (let c = 0; c < L; c++) {
      const p = cxy(RG[c][0], RG[c][1]);
      const owner = c % seg === 0 ? c / seg : -1;
      const isSafe = safeOff.includes(c % seg);
      const isStart = owner >= 0;
      const fill = isStart ? CLASSIC_COLORS[owner] : '#ffffff';
      out.push(`<rect x="${f(p.x - C / 2)}" y="${f(p.y - C / 2)}" width="${C}" height="${C}" fill="${fill}" stroke="#1e293b" stroke-width="1.6"/>`);
      if (isSafe && !isStart) {
        out.push(`<text x="${f(p.x)}" y="${f(p.y + 1)}" text-anchor="middle" dominant-baseline="central" font-size="24" fill="#1e293b" pointer-events="none">&#9734;</text>`);
      }
    }

    // outer tip inward arrows ([7,0] right, [0,7] down, [7,14] left, [14,7] up)
    const tipArrows = [
      { r: 7, c: 0, dx: 1, dy: 0 },
      { r: 0, c: 7, dx: 0, dy: 1 },
      { r: 7, c: 14, dx: -1, dy: 0 },
      { r: 14, c: 7, dx: 0, dy: -1 }
    ];
    for (let corner = 0; corner < 4; corner++) {
      const a = tipArrows[corner];
      const p = cxy(a.r, a.c);
      const deg = Math.atan2(a.dy, a.dx) * 180 / Math.PI;
      out.push(`<g transform="translate(${f(p.x)},${f(p.y)}) rotate(${f(deg)})">`);
      out.push(`<path d="M-12 -3 L2 -3 L2 -8 L13 0 L2 8 L2 3 L-12 3 Z" fill="${CLASSIC_COLORS[corner]}" stroke="#1e293b" stroke-width="0.8"/>`);
      out.push('</g>');
    }

    // grid lines for any remaining empty cross cells
    const drawn = new Set();
    RG.forEach(([r, c]) => drawn.add(r + ',' + c));
    for (let s = 0; s < 4; s++) { LG[s].forEach(([r, c]) => drawn.add(r + ',' + c)); }
    CENTER_ADJ.forEach(([r, c]) => drawn.add(r + ',' + c));
    for (let r = 0; r < 15; r++) {
      for (let c = 0; c < 15; c++) {
        const inCross = (r >= 6 && r <= 8) || (c >= 6 && c <= 8);
        const inYard = (r < 6 && c < 6) || (r < 6 && c > 8) || (r > 8 && c < 6) || (r > 8 && c > 8);
        if (inCross && !inYard && !drawn.has(r + ',' + c)) {
          const p = cxy(r, c);
          out.push(`<rect x="${f(p.x - C / 2)}" y="${f(p.y - C / 2)}" width="${C}" height="${C}" fill="#ffffff" stroke="#1e293b" stroke-width="1.6"/>`);
        }
      }
    }

    // centre hub - 4 coloured triangles
    const ch = aW / 2;
    const triVerts = [
      `M${f(-ch)} ${f(-ch)} L${f(-ch)} ${f(ch)} L0 0 Z`,
      `M${f(-ch)} ${f(-ch)} L${f(ch)} ${f(-ch)} L0 0 Z`,
      `M${f(ch)} ${f(-ch)} L${f(ch)} ${f(ch)} L0 0 Z`,
      `M${f(-ch)} ${f(ch)} L${f(ch)} ${f(ch)} L0 0 Z`
    ];
    for (let corner = 0; corner < 4; corner++) {
      out.push(`<path d="${triVerts[corner]}" fill="${CLASSIC_COLORS[corner]}" stroke="#1e293b" stroke-width="2.2"/>`);
    }

    return out.join('');
  }

  // ========================= HEXAGONAL LUDO BOARD (5-6 players) =========================
  // Classic 6-arm hexagonal board (seg=13, L=78, ringLen=77, laneLen=5, HOME=82)
  // matching 4-player rules for both 5 and 6 players.

  function hexHubSlots(k) {
    switch (k) {
      case 1: return [[66, 0]];
      case 2: return [[66, -15], [66, 15]];
      case 3: return [[56, 0], [78, -16], [78, 16]];
      default: return [[56, -12], [56, 12], [80, -18], [80, 18]];
    }
  }

  function hexYardOffsets(k) {
    switch (k) {
      case 1: return [[0, 0]];
      case 2: return [[-26, 0], [26, 0]];
      case 3: return [[-26, -22], [26, -22], [0, 24]];
      default: return [[-26, -26], [26, -26], [-26, 26], [26, 26]];
    }
  }

  function layoutHex(n, seg, k, slots) {
    const activeSlots = Array.isArray(slots) && slots.length === n
      ? slots
      : Array.from({ length: n }, (_, i) => i);
    const L = seg * 6, ringLen = L - 1, laneLen = 5, HOME = ringLen + laneLen;
    const W = 38;
    const H = 51;
    const HUB_R = 3 * W;                        // 114: flat edge width == 3*W
    const inner_r = HUB_R * Math.sqrt(3) / 2;   // ~98.73: apothem of center hexagon
    const R_ARM_OUT = inner_r + 6 * H;          // ~404.73: outer tip of each arm
    const YARD_DIST = 286;
    const YARD_R = 76;
    const cr = 18;
    const tr = 14;

    // 6 arms clockwise starting at 12 o'clock (-90°):
    // Purple (12), Green (2), Red (4), Blue (6), Indigo (8), Lime (10)
    const armAngle = Array.from({ length: 6 }, (_, a) => (a * Math.PI) / 3 - Math.PI / 2);
    const armColors = ['#a8209d', '#16a34a', '#ef4444', '#2563eb', '#5b3cc4', '#84a814'];
    const armInk = ['#ffffff', '#ffffff', '#ffffff', '#ffffff', '#ffffff', '#ffffff'];
    const armNames = ['Purple', 'Green', 'Red', 'Blue', 'Indigo', 'Lime'];
    const starColors = ['#84a814', '#a8209d', '#16a34a', '#ef4444', '#2563eb', '#5b3cc4'];

    const cellXY = (theta, row, col) => {
      const dx = Math.cos(theta), dy = Math.sin(theta);
      const px = -dy, py = dx; // clockwise perpendicular looking outward
      const r = inner_r + (6 - row + 0.5) * H;
      return { x: r * dx + col * W * px, y: r * dy + col * W * py, a: theta };
    };

    // 78 ring cells clockwise (13 per arm):
    // 0..4: arm a Right col rows 2..6 (0 = START cell)
    // 5..9: arm a+1 Left col rows 6..2 (8 = STAR safe cell)
    // 10..12: arm a+1 outer tip row 1 (Left, Center, Right)
    const ring = [];
    for (let a = 0; a < 6; a++) {
      const t0 = armAngle[a], t1 = armAngle[(a + 1) % 6];
      for (const row of [2, 3, 4, 5, 6]) ring.push(cellXY(t0, row, 1));
      for (const row of [6, 5, 4, 3, 2]) ring.push(cellXY(t1, row, -1));
      for (const col of [-1, 0, 1]) ring.push(cellXY(t1, 1, col));
    }

    const allYardCenter = [];
    for (let a = 0; a < 6; a++) {
      const ya = armAngle[a] + Math.PI / 6;
      allYardCenter.push({ x: YARD_DIST * Math.cos(ya), y: YARD_DIST * Math.sin(ya) });
    }

    const lane = [], hub = [], yard = [], yardCenter = [], laneAngle = [];
    const colors = [], ink = [], names = [];
    const holeOffsets = hexYardOffsets(k);

    for (let s = 0; s < n; s++) {
      const a = activeSlots[s];
      const theta = armAngle[a];
      const dx = Math.cos(theta), dy = Math.sin(theta);
      const px = -dy, py = dx;
      laneAngle.push(theta);
      lane.push([2, 3, 4, 5, 6].map((row) => cellXY(theta, row, 0)));
      hub.push(hexHubSlots(k).map(([r, perp]) => ({
        x: r * dx + perp * px,
        y: r * dy + perp * py
      })));
      const yc = allYardCenter[a];
      yardCenter.push(yc);
      yard.push(holeOffsets.map(([ox, oy]) => ({ x: yc.x + ox, y: yc.y + oy })));
      colors.push(armColors[a]);
      ink.push(armInk[a]);
      names.push(armNames[a]);
    }

    function tokenXY(seat, p, t) {
      if (p < 0) return yard[seat][t];
      if (p < ringLen) return ring[(activeSlots[seat] * seg + p) % L];
      if (p < HOME) return lane[seat][p - ringLen];
      return hub[seat][t];
    }

    return {
      n, seg, k, L, ringLen, laneLen, HOME, slots: activeSlots,
      cr, tr, spacing: H, ring, lane, hub, yard,
      yardCenter, laneAngle, laneStep: H, tokenXY,
      boardType: 'hex', R_ARM_OUT, HUB_R, YARD_R, YARD_DIST, W, H, inner_r,
      armAngle, armColors, armInk, armNames, starColors, allYardCenter,
      colors, ink, names, viewBox: '-424 -424 848 848'
    };
  }

  function staticSvgHex(B, players) {
    const out = [];
    const f = v => v.toFixed(1);
    const {
      k, slots, R_ARM_OUT, HUB_R, YARD_R, W, H, inner_r,
      armAngle, armColors, armNames, starColors, allYardCenter
    } = B;

    // 1. Six colored wedge yards between the 6 arms (forming a 12-sided board)
    const emptyOffsets = hexYardOffsets(k);
    for (let a = 0; a < 6; a++) {
      const seat = slots.indexOf(a);
      const t0 = armAngle[a];
      const t1 = armAngle[(a + 1) % 6];
      const ya = t0 + Math.PI / 6;
      const col = armColors[a];
      const dimmed = seat < 0;

      const hubPt = { x: HUB_R * Math.cos(ya), y: HUB_R * Math.sin(ya) };
      const p0 = {
        x: R_ARM_OUT * Math.cos(t0) - 1.5 * W * Math.sin(t0),
        y: R_ARM_OUT * Math.sin(t0) + 1.5 * W * Math.cos(t0)
      };
      const p1 = {
        x: R_ARM_OUT * Math.cos(t1) + 1.5 * W * Math.sin(t1),
        y: R_ARM_OUT * Math.sin(t1) - 1.5 * W * Math.cos(t1)
      };
      const yc = allYardCenter[a];

      out.push(`<g${seat >= 0 ? ` id="yard-${seat}"` : ''} class="yard${dimmed ? ' yard-empty' : ''}"${dimmed ? ' opacity="0.4"' : ''}>`);

      // Outer player name tab along the outer edge of the wedge
      const midX = (p0.x + p1.x) / 2, midY = (p0.y + p1.y) / 2;
      const tabDeg = (ya * 180) / Math.PI + 90;
      const nm = seat >= 0 ? (players && players[seat] ? players[seat].name : armNames[a]) : armNames[a];
      out.push(`<g transform="translate(${f(midX)},${f(midY)}) rotate(${f(tabDeg)})">`);
      out.push(`<rect x="-92" y="-34" width="184" height="34" rx="8" fill="${col}" stroke="#1e293b" stroke-width="2.5"/>`);
      if (seat >= 0) {
        const effDeg = (((tabDeg + (B.rotDeg || 0)) % 360) + 540) % 360 - 180;
        const flip = effDeg > 90 || effDeg < -90 ? ' transform="rotate(180,0,-17)"' : '';
        out.push(`<text class="yard-name" y="-17"${flip} text-anchor="middle" dominant-baseline="central" font-size="14" font-weight="800" fill="#ffffff">${escapeXml(shorten(nm, 14))}</text>`);
      }
      out.push('</g>');

      // Wedge triangle yard + inner circle ring + 4 white token slots
      out.push(`<polygon class="yard-ring" points="${f(hubPt.x)},${f(hubPt.y)} ${f(p0.x)},${f(p0.y)} ${f(p1.x)},${f(p1.y)}" fill="${col}" stroke="#1e293b" stroke-width="2.8"/>`);
      out.push(`<circle cx="${f(yc.x)}" cy="${f(yc.y)}" r="${YARD_R}" fill="${col}" stroke="#1e293b" stroke-width="2"/>`);

      const holes = seat >= 0 ? B.yard[seat] : emptyOffsets.map(([ox, oy]) => ({ x: yc.x + ox, y: yc.y + oy }));
      for (const q of holes) {
        out.push(`<circle cx="${f(q.x)}" cy="${f(q.y)}" r="${f(B.tr + 5)}" fill="#ffffff" stroke="#1e293b" stroke-width="1.8"/>`);
      }
      out.push('</g>');
    }

    // 2. Central hexagonal hub (6 colored triangles) + dark hex emblem with 6-pip die
    for (let a = 0; a < 6; a++) {
      const theta = armAngle[a];
      const a1 = theta - Math.PI / 6;
      const a2 = theta + Math.PI / 6;
      const p1 = { x: HUB_R * Math.cos(a1), y: HUB_R * Math.sin(a1) };
      const p2 = { x: HUB_R * Math.cos(a2), y: HUB_R * Math.sin(a2) };
      out.push(`<polygon points="0,0 ${f(p1.x)},${f(p1.y)} ${f(p2.x)},${f(p2.y)}" fill="${armColors[a]}" stroke="#1e293b" stroke-width="2"/>`);
    }
    const midHexPts = Array.from({ length: 6 }, (_, i) => {
      const a = (i * Math.PI) / 3 + Math.PI / 6;
      return `${f(52 * Math.cos(a))},${f(52 * Math.sin(a))}`;
    }).join(' ');
    out.push(`<polygon points="${midHexPts}" fill="#3b0764" stroke="#1e293b" stroke-width="2.5"/>`);

    // 3. Six arms (6 rows x 3 columns each; row 1 = outer tip, row 6 = hub edge)
    for (let a = 0; a < 6; a++) {
      const theta = armAngle[a];
      const deg = (theta * 180) / Math.PI - 90;
      const col = armColors[a];
      const starCol = starColors[a];

      out.push(`<g transform="rotate(${f(deg)})">`);
      for (let row = 1; row <= 6; row++) {
        const y = inner_r + (6 - row) * H;
        const cy = y + H * 0.5;

        // Right column in world coords (clockwise side) sits at x = -1.5*W
        const rx = -1.5 * W;
        const isStart = row === 2;
        out.push(`<rect x="${f(rx)}" y="${f(y)}" width="${W}" height="${H}" fill="${isStart ? col : '#ffffff'}" fill-opacity="${isStart ? '0.28' : '1'}" stroke="#1e293b" stroke-width="1.5"/>`);
        if (isStart) {
          out.push(`<path d="M${f(rx + W * 0.5)} ${f(cy - 14)} L${f(rx + W * 0.22)} ${f(cy - 1)} L${f(rx + W * 0.39)} ${f(cy - 1)} L${f(rx + W * 0.39)} ${f(cy + 14)} L${f(rx + W * 0.61)} ${f(cy + 14)} L${f(rx + W * 0.61)} ${f(cy - 1)} L${f(rx + W * 0.78)} ${f(cy - 1)} Z" fill="${col}"/>`);
        }

        // Center column: row 1 is outer tip shared track (white); rows 2..6 are 5 colored home-lane cells
        const cx = -0.5 * W;
        if (row === 1) {
          out.push(`<rect x="${f(cx)}" y="${f(y)}" width="${W}" height="${H}" fill="#ffffff" stroke="#1e293b" stroke-width="1.5"/>`);
        } else {
          out.push(`<rect x="${f(cx)}" y="${f(y)}" width="${W}" height="${H}" fill="${col}" stroke="#1e293b" stroke-width="1.5"/>`);
          out.push(`<polygon points="0,${f(cy - 10)} -6,${f(cy + 5)} 6,${f(cy + 5)}" fill="#ffffff" opacity="0.88"/>`);
        }

        // Left column in world coords (counter-clockwise side) sits at x = +0.5*W
        const lx = 0.5 * W;
        out.push(`<rect x="${f(lx)}" y="${f(y)}" width="${W}" height="${H}" fill="#ffffff" stroke="#1e293b" stroke-width="1.5"/>`);
        if (row === 3) {
          out.push(`<text x="${f(lx + W * 0.5)}" y="${f(cy + 1)}" text-anchor="middle" dominant-baseline="central" fill="${starCol}" font-size="27" font-weight="900">&#9733;</text>`);
        }
      }
      out.push('</g>');
    }

    return out.join('');
  }

  // ========================= OCTAGONAL LUDO BOARD (7-8 players) =========================
  // Classic 8-arm octagonal board (seg=13, L=104, ringLen=103, laneLen=5, HOME=108)
  // matching 4-player rules for both 7 and 8 players.

  function octHubSlots(k) {
    switch (k) {
      case 1: return [[82, 0]];
      case 2: return [[86, -15], [86, 15]];
      case 3: return [[72, 0], [102, -18], [102, 18]];
      default: return [[74, -14], [74, 14], [104, -21], [104, 21]];
    }
  }

  function octYardOffsets(k) {
    switch (k) {
      case 1: return [[0, 0]];
      case 2: return [[-24, 0], [24, 0]];
      case 3: return [[-24, -20], [24, -20], [0, 22]];
      default: return [[-25, -25], [25, -25], [-25, 25], [25, 25]];
    }
  }

  function layoutOct(n, seg, k, slots) {
    const activeSlots = Array.isArray(slots) && slots.length === n
      ? slots
      : Array.from({ length: n }, (_, i) => i);
    const L = seg * 8, ringLen = L - 1, laneLen = 5, HOME = ringLen + laneLen;
    const R_OCT = 492;
    const BORDER = 16;
    const W = 36;
    const H = 50;
    const inner_r = (1.5 * W) / Math.tan(Math.PI / 8); // ~130.37: apothem of center octagon
    const HUB_R = inner_r / Math.cos(Math.PI / 8);      // ~141.11: circumradius of center octagon
    const R_OCT_IN = R_OCT - BORDER / Math.cos(Math.PI / 8);
    const YARD_DIST = 348;
    const cr = 17;
    const tr = 13.5;

    // 8 arms clockwise starting at 12 o'clock (-90°):
    // Red (12), Orange (1:30), Yellow (3), Purple (4:30), Pink (6), Cyan (7:30), Blue (9), Green (10:30)
    const armAngle = Array.from({ length: 8 }, (_, a) => (a * Math.PI) / 4 - Math.PI / 2);
    const armColors = ['#e5484d', '#f97316', '#f5b301', '#9333ea', '#ec4899', '#06b6d4', '#2563eb', '#16a34a'];
    const armInk = ['#ffffff', '#ffffff', '#2b2100', '#ffffff', '#ffffff', '#00323d', '#ffffff', '#ffffff'];
    const armNames = ['Red', 'Orange', 'Yellow', 'Purple', 'Pink', 'Cyan', 'Blue', 'Green'];

    const cellXY = (theta, row, col) => {
      const dx = Math.cos(theta), dy = Math.sin(theta);
      const px = -dy, py = dx; // clockwise perpendicular looking outward
      const r = inner_r + (6 - row + 0.5) * H;
      return { x: r * dx + col * W * px, y: r * dy + col * W * py, a: theta };
    };

    // 104 ring cells clockwise (13 per arm):
    // 0..4: arm a Right col rows 2..6 (0 = START cell)
    // 5..9: arm a+1 Left col rows 6..2 (8 = STAR safe cell)
    // 10..12: arm a+1 outer tip row 1 (Left, Center, Right)
    const ring = [];
    for (let a = 0; a < 8; a++) {
      const t0 = armAngle[a], t1 = armAngle[(a + 1) % 8];
      for (const row of [2, 3, 4, 5, 6]) ring.push(cellXY(t0, row, 1));
      for (const row of [6, 5, 4, 3, 2]) ring.push(cellXY(t1, row, -1));
      for (const col of [-1, 0, 1]) ring.push(cellXY(t1, 1, col));
    }

    const allYardCenter = [];
    const allYard = [];
    const holeOffsets = octYardOffsets(k);
    for (let a = 0; a < 8; a++) {
      const ya = armAngle[a] + Math.PI / 8;
      const yc = { x: YARD_DIST * Math.cos(ya), y: YARD_DIST * Math.sin(ya) };
      allYardCenter.push(yc);
      const cosY = Math.cos(ya), sinY = Math.sin(ya);
      allYard.push(holeOffsets.map(([ox, oy]) => ({
        x: yc.x + ox * cosY - oy * sinY,
        y: yc.y + ox * sinY + oy * cosY
      })));
    }

    const lane = [], hub = [], yard = [], yardCenter = [], laneAngle = [];
    const colors = [], ink = [], names = [];

    for (let s = 0; s < n; s++) {
      const a = activeSlots[s];
      const theta = armAngle[a];
      const dx = Math.cos(theta), dy = Math.sin(theta);
      const px = -dy, py = dx;
      laneAngle.push(theta);
      lane.push([2, 3, 4, 5, 6].map((row) => cellXY(theta, row, 0)));
      hub.push(octHubSlots(k).map(([r, perp]) => ({
        x: r * dx + perp * px,
        y: r * dy + perp * py
      })));
      yardCenter.push(allYardCenter[a]);
      yard.push(allYard[a]);
      colors.push(armColors[a]);
      ink.push(armInk[a]);
      names.push(armNames[a]);
    }

    function tokenXY(seat, p, t) {
      if (p < 0) return yard[seat][t];
      if (p < ringLen) return ring[(activeSlots[seat] * seg + p) % L];
      if (p < HOME) return lane[seat][p - ringLen];
      return hub[seat][t];
    }

    return {
      n, seg, k, L, ringLen, laneLen, HOME, slots: activeSlots,
      cr, tr, spacing: H, ring, lane, hub, yard,
      yardCenter, laneAngle, laneStep: H, tokenXY,
      boardType: 'oct', R_OCT, R_OCT_IN, HUB_R, W, H, inner_r,
      armAngle, armColors, armInk, armNames, allYardCenter, allYard,
      colors, ink, names, viewBox: '-498 -498 996 996'
    };
  }

  function staticSvgOct(B, players) {
    const out = [];
    const f = v => v.toFixed(1);
    const {
      slots, R_OCT, R_OCT_IN, HUB_R, W, H, inner_r,
      armAngle, armColors, armNames, allYardCenter, allYard, tr
    } = B;

    const rEdge = R_OCT * Math.cos(Math.PI / 8);
    const rEdgeIn = R_OCT_IN * Math.cos(Math.PI / 8);

    // 1. Outer octagon backdrop + colored perimeter rim per wedge
    const octPts = Array.from({ length: 8 }, (_, i) => {
      const a = armAngle[i] + Math.PI / 8;
      return `${f(R_OCT * Math.cos(a))},${f(R_OCT * Math.sin(a))}`;
    }).join(' ');
    out.push(`<polygon points="${octPts}" fill="#1e293b" stroke="#0f172a" stroke-width="4"/>`);

    // 2. Eight colored wedge yards (with outer colored border strip + 4 rounded-square slots)
    for (let a = 0; a < 8; a++) {
      const t0 = armAngle[a];
      const t1 = armAngle[(a + 1) % 8];
      const ya = t0 + Math.PI / 8;
      const col = armColors[a];
      const seat = slots.indexOf(a);
      const dimmed = seat < 0;

      // Outer border segment from t0 to t1 (around vertex at ya)
      const b0 = { x: rEdge * Math.cos(t0) - 1.5 * W * Math.sin(t0), y: rEdge * Math.sin(t0) + 1.5 * W * Math.cos(t0) };
      const b1 = { x: R_OCT * Math.cos(ya), y: R_OCT * Math.sin(ya) };
      const b2 = { x: rEdge * Math.cos(t1) + 1.5 * W * Math.sin(t1), y: rEdge * Math.sin(t1) - 1.5 * W * Math.cos(t1) };

      const pIn = { x: HUB_R * Math.cos(ya), y: HUB_R * Math.sin(ya) };
      const p0 = { x: rEdgeIn * Math.cos(t0) - 1.5 * W * Math.sin(t0), y: rEdgeIn * Math.sin(t0) + 1.5 * W * Math.cos(t0) };
      const pV = { x: R_OCT_IN * Math.cos(ya), y: R_OCT_IN * Math.sin(ya) };
      const p1 = { x: rEdgeIn * Math.cos(t1) + 1.5 * W * Math.sin(t1), y: rEdgeIn * Math.sin(t1) - 1.5 * W * Math.cos(t1) };

      out.push(`<g${seat >= 0 ? ` id="yard-${seat}"` : ''} class="yard${dimmed ? ' yard-empty' : ''}"${dimmed ? ' opacity="0.4"' : ''}>`);
      out.push(`<polygon points="${f(p0.x)},${f(p0.y)} ${f(b0.x)},${f(b0.y)} ${f(b1.x)},${f(b1.y)} ${f(b2.x)},${f(b2.y)} ${f(p1.x)},${f(p1.y)} ${f(pV.x)},${f(pV.y)}" fill="${col}" stroke="#1e293b" stroke-width="1.8"/>`);
      out.push(`<polygon class="yard-ring" points="${f(pIn.x)},${f(pIn.y)} ${f(p0.x)},${f(p0.y)} ${f(pV.x)},${f(pV.y)} ${f(p1.x)},${f(p1.y)}" fill="${col}" stroke="#1e293b" stroke-width="2"/>`);

      // 4 square token slots inside the wedge
      const degY = (ya * 180) / Math.PI;
      const sz = tr * 2 + 12;
      for (const q of allYard[a]) {
        out.push(`<rect x="${f(q.x - sz / 2)}" y="${f(q.y - sz / 2)}" width="${f(sz)}" height="${f(sz)}" rx="6" fill="#ffffff" fill-opacity="0.62" stroke="#1e293b" stroke-width="1.6" transform="rotate(${f(degY)}, ${f(q.x)}, ${f(q.y)})"/>`);
      }

      if (seat >= 0) {
        const nm = players && players[seat] ? players[seat].name : armNames[a];
        const lc = { x: 416 * Math.cos(ya), y: 416 * Math.sin(ya) };
        const rot = B.rotDeg || 0;
        out.push(`<g transform="translate(${f(lc.x)},${f(lc.y)}) rotate(${f(-rot)})">`);
        out.push('<rect x="-50" y="-11" width="100" height="22" rx="11" fill="#0f172a" fill-opacity="0.86" stroke="#ffffff" stroke-width="1.3"/>');
        out.push(`<text class="yard-name" x="0" y="0" text-anchor="middle" dominant-baseline="central" font-size="11.5" font-weight="800" fill="#ffffff">${escapeXml(shorten(nm, 11))}</text>`);
        out.push('</g>');
      }
      out.push('</g>');
    }

    // 3. Central octagonal hub (8 colored triangles)
    for (let a = 0; a < 8; a++) {
      const theta = armAngle[a];
      const a1 = theta - Math.PI / 8;
      const a2 = theta + Math.PI / 8;
      const p1 = { x: HUB_R * Math.cos(a1), y: HUB_R * Math.sin(a1) };
      const p2 = { x: HUB_R * Math.cos(a2), y: HUB_R * Math.sin(a2) };
      out.push(`<polygon points="0,0 ${f(p1.x)},${f(p1.y)} ${f(p2.x)},${f(p2.y)}" fill="${armColors[a]}" stroke="#1e293b" stroke-width="2"/>`);
    }

    // 4. Eight arms (6 rows x 3 columns each; row 1 = outer tip, row 6 = hub edge)
    for (let a = 0; a < 8; a++) {
      const theta = armAngle[a];
      const deg = (theta * 180) / Math.PI - 90;
      const col = armColors[a];
      const starCol = armColors[(a + 7) % 8];

      out.push(`<g transform="rotate(${f(deg)})">`);
      for (let row = 1; row <= 6; row++) {
        const y = inner_r + (6 - row) * H;
        const cy = y + H * 0.5;

        // Right column in world coords (clockwise side) sits at x = -1.5*W
        const rx = -1.5 * W;
        const isStart = row === 2;
        out.push(`<rect x="${f(rx)}" y="${f(y)}" width="${W}" height="${H}" fill="${isStart ? col : '#ffffff'}" fill-opacity="${isStart ? '0.26' : '1'}" stroke="#1e293b" stroke-width="1.3"/>`);
        if (isStart) {
          out.push(`<path d="M${f(rx + W * 0.5)} ${f(cy - 13)} L${f(rx + W * 0.22)} ${f(cy - 1)} L${f(rx + W * 0.39)} ${f(cy - 1)} L${f(rx + W * 0.39)} ${f(cy + 13)} L${f(rx + W * 0.61)} ${f(cy + 13)} L${f(rx + W * 0.61)} ${f(cy - 1)} L${f(rx + W * 0.78)} ${f(cy - 1)} Z" fill="#1e293b"/>`);
        }

        // Center column: row 1 is white outer tip shared track; rows 2..6 are 5 colored home-lane cells
        const cx = -0.5 * W;
        if (row === 1) {
          out.push(`<rect x="${f(cx)}" y="${f(y)}" width="${W}" height="${H}" fill="#ffffff" stroke="#1e293b" stroke-width="1.3"/>`);
        } else {
          out.push(`<rect x="${f(cx)}" y="${f(y)}" width="${W}" height="${H}" fill="${col}" stroke="#1e293b" stroke-width="1.3"/>`);
          out.push(`<polygon points="0,${f(cy - 9)} -5.5,${f(cy + 5)} 5.5,${f(cy + 5)}" fill="#ffffff" opacity="0.88"/>`);
        }

        // Left column in world coords (counter-clockwise side) sits at x = +0.5*W
        const lx = 0.5 * W;
        out.push(`<rect x="${f(lx)}" y="${f(y)}" width="${W}" height="${H}" fill="#ffffff" stroke="#1e293b" stroke-width="1.3"/>`);
        if (row === 3) {
          out.push(`<text x="${f(lx + W * 0.5)}" y="${f(cy + 1)}" text-anchor="middle" dominant-baseline="central" fill="${starCol}" font-size="25" font-weight="900">&#9733;</text>`);
        }
      }
      out.push('</g>');
    }

    return out.join('');
  }

  // ========================= DISPATCH =========================

  /** Build every position needed to draw and animate a board. */
  function layout(n, seg, k, slots) {
    if (n <= 4) return layoutClassic(n, seg, k, slots);
    if (n >= 5 && n <= 6) return layoutHex(n, seg, k, slots);
    if (n >= 7 && n <= 8) return layoutOct(n, seg, k, slots);
    return layoutCircular(n, seg, k);
  }

  /** Markup for everything on the board that never moves. */
  function staticSvg(B, players) {
    if (B.boardType === 'classic') return staticSvgClassic(B, players);
    if (B.boardType === 'hex') return staticSvgHex(B, players);
    if (B.boardType === 'oct') return staticSvgOct(B, players);
    return staticSvgCircular(B, players);
  }

  /** Offsets for several tokens sharing one cell, plus a size scale. */
  function stackLayout(m, tr) {
    if (m <= 1) return { offsets: [[0, 0]], scale: 1 };
    if (m <= 6) {
      const r = tr * 0.62;
      const offsets = Array.from({ length: m }, (_, i) => {
        const a = (2 * Math.PI * i) / m - Math.PI / 2;
        return [r * Math.cos(a), r * Math.sin(a)];
      });
      return { offsets, scale: m <= 3 ? 0.78 : 0.68 };
    }
    const golden = Math.PI * (3 - Math.sqrt(5));
    const offsets = Array.from({ length: m }, (_, i) => {
      const r = tr * 0.42 * Math.sqrt(i + 0.5);
      return [r * Math.cos(i * golden), r * Math.sin(i * golden)];
    });
    return { offsets, scale: 0.5 };
  }

  /** Rotation in degrees around (0,0) to place `mySeat` in the bottom-right corner. */
  function boardRotation(B, mySeat) {
    if (!B || mySeat == null || mySeat < 0) return 0;
    const slot = B.slots ? B.slots[mySeat] : mySeat;
    if (slot == null || slot < 0) return 0;
    if (B.boardType === 'classic') return ((2 - slot + 4) % 4) * 90;
    if (B.boardType === 'hex') return ((2 - slot + 6) % 6) * 60;
    if (B.boardType === 'oct') return ((3 - slot + 8) % 8) * 45;
    if (B.n) return 45 - ((slot * 360) / B.n - 90);
    return 0;
  }

  return {
    COLORS, INK, NAMES, R, HUB, YARD_R, YARD_DIST, LANE,
    layout, stackLayout, staticSvg, boardRotation, shorten
  };
});
