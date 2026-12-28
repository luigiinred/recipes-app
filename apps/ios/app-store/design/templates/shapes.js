// Cut-paper food: straight scissor cuts, a cream paper edge and a hard shadow, so it reads on any background color.
const EDGE = '#FFF6E6';
function rng(seed) { return () => (seed = (seed * 16807) % 2147483647) / 2147483647; }
const pt = (cx, cy, r, a) => [cx + r * Math.cos(a), cy + r * Math.sin(a)];
const dee = p => `M${p.map(q => q.map(v => v.toFixed(1)).join(' ')).join('L')}Z`;
const poly = (p, fill, sw = 6, stroke = fill) => `<path d="${dee(p)}" fill="${fill}" stroke="${stroke}" stroke-width="${sw}" stroke-linejoin="round"/>`;
const blob = (cx, cy, r, n, j, seed) => { const R = rng(seed); return Array.from({ length: n }, (_, i) => pt(cx, cy, r * (1 - j * R()), i / n * 2 * Math.PI)); };
const cut = (s, d = 14) => `<g style="filter:drop-shadow(${d}px ${d * 1.2}px 0 rgba(25,10,5,.2))">${s}</g>`;

function tomatoArt(cx, cy, r, { seed = 7, rot = 0, n = 6, edge = 34, skin = '#D92F1D', flesh = '#F4694A', gel = '#D92F1D', pip = '#FFE3AE' } = {}) {
  const outer = blob(cx, cy, r, 34, .035, seed);
  let s = (edge ? poly(outer, EDGE, edge * 2) : '') + poly(outer, skin) + poly(blob(cx, cy, r * .9, 30, .03, seed + 3), flesh);
  const R = rng(seed + 11), step = 2 * Math.PI / n;
  for (let i = 0; i < n; i++) {
    const a = i * step, h = step * .37, w = .96 + R() * .06;
    s += poly([pt(cx, cy, r * .25, a), pt(cx, cy, r * .5, a - h * .86), pt(cx, cy, r * .74 * w, a - h), pt(cx, cy, r * .81, a - h * .45), pt(cx, cy, r * .81 * w, a + h * .4), pt(cx, cy, r * .73, a + h), pt(cx, cy, r * .48, a + h * .8)], gel);
    [[.44, 0], [.58, -.42], [.6, .4], [.71, 0]].forEach(([d, o]) => { const [x, y] = pt(cx, cy, r * d, a + o * h); s += `<path transform="translate(${x} ${y}) rotate(${a * 57.3 + o * 30}) scale(${r / 700})" d="M-46 0L-8 -21L30 -17L44 0L28 18L-10 20Z" fill="${pip}"/>`; });
  }
  return `<g transform="rotate(${rot} ${cx} ${cy})">${s}</g>`;
}
const tomato = (...a) => cut(tomatoArt(...a));

function lemon(cx, cy, r, rot, seed = 5, edge = 30) {
  const half = (rr, n, sd) => { const R = rng(sd); return Array.from({ length: n }, (_, i) => pt(cx, cy, rr * (1 - .02 * R()), i / (n - 1) * Math.PI)); };
  const rind = half(r, 20, seed);
  let s = poly(rind, EDGE, edge * 2) + poly(rind, '#FFB800') + poly(half(r * .9, 18, seed + 1), '#FFF3CF');
  for (let i = 0; i < 5; i++) { const a = (i + .5) / 5 * Math.PI, h = Math.PI / 5 * .41, q = pt(cx, cy, r * .1, a); q[1] += r * .03;
    s += poly([q, pt(cx, cy, r * .76, a - h), pt(cx, cy, r * .82, a - h * .4), pt(cx, cy, r * .82, a + h * .45), pt(cx, cy, r * .76, a + h)], '#FFD24A'); }
  return cut(`<g transform="rotate(${rot} ${cx} ${cy})">${s}</g>`);
}
function leaf(x, y, L, rot, fill = '#2E9A62', vein = '#BFE3A8') {
  const p = [[0, 0], [.12, -.13], [.3, -.25], [.5, -.29], [.7, -.22], [.88, -.09], [1, 0], [.87, .1], [.69, .22], [.48, .28], [.28, .23], [.11, .12]].map(q => [q[0] * L, q[1] * L]);
  const v = (a, b, w) => { const dx = b[0] - a[0], dy = b[1] - a[1], l = Math.hypot(dx, dy); return `<path d="M${(a[0] - dy / l * w) * L} ${(a[1] + dx / l * w) * L}L${b[0] * L} ${b[1] * L}L${(a[0] + dy / l * w) * L} ${(a[1] - dx / l * w) * L}Z" fill="${vein}"/>`; };
  return cut(`<g transform="translate(${x} ${y}) rotate(${rot})">${poly(p, EDGE, 52)}${poly(p, fill)}${v([.02, 0], [.9, 0], .017)}${[.2, .38, .56].map(t => v([t, 0], [t + .17, -.17], .011) + v([t, 0], [t + .17, .165], .011)).join('')}</g>`, 12);
}
function berry(cx, cy, r, rot = 0, seed = 3) {
  const o = blob(cx, cy, r, 18, .04, seed), star = Array.from({ length: 10 }, (_, i) => pt(cx - r * .12, cy - r * .14, r * (i % 2 ? .2 : .46), i / 10 * 2 * Math.PI));
  return cut(`<g transform="rotate(${rot} ${cx} ${cy})">${poly(o, EDGE, 44)}${poly(o, '#5468E0')}${poly(blob(cx - r * .1, cy - r * .12, r * .66, 14, .05, seed + 1), '#7285F2')}${poly(star, '#26348F')}</g>`, 11);
}
// More foods, each drawn around 0,0 and placed with put(x, y, scale, rotation, art).
const put = (x, y, s, r, art) => cut(`<g transform="translate(${x} ${y}) rotate(${r}) scale(${s})">${art}</g>`, 12);
const E = p => poly(p, EDGE, 54);
const el = (cx, cy, rx, ry, n, seed, j = .04) => blob(0, 0, 1, n, j, seed).map(([x, y]) => [cx + x * rx, cy + y * ry]);
const arrow = (x, y, a, l, w) => [[x, y], [x + l * .5 * Math.cos(a) - w * Math.sin(a), y + l * .5 * Math.sin(a) + w * Math.cos(a)], [x + l * Math.cos(a), y + l * Math.sin(a)], [x + l * .5 * Math.cos(a) + w * Math.sin(a), y + l * .5 * Math.sin(a) - w * Math.cos(a)]];
const FOODS = {
  peas() { const b = [[-350, -20], [-250, -120], [-90, -165], [90, -165], [245, -115], [360, 0], [240, 70], [85, 112], [-95, 112], [-255, 60]];
    return E(b) + poly(b, '#4FAE5C') + poly(b.map(([x, y]) => [x * .84, y * .66 - 8]), '#1F6B3A') + [-190, -98, 0, 98, 188].map((x, i) => poly(blob(x, -24, 60 - Math.abs(i - 2) * 6, 12, .05, i + 2), '#A6DC6E')).join(''); },
  strawberry() { const b = [[-195, -110], [-90, -170], [90, -170], [195, -110], [205, 10], [135, 160], [0, 270], [-135, 160], [-205, 10]], c = Array.from({ length: 12 }, (_, i) => pt(0, -160, i % 2 ? 60 : 165, i / 12 * 2 * Math.PI)).map(([x, y]) => [x, -160 + (y + 160) * .6]);
    return E(b) + E(c) + poly(b, '#F0455C') + [[-100, -40], [0, -60], [100, -40], [-60, 40], [50, 40], [-10, 130], [-120, 40], [120, 50], [0, 200], [60, 120]].map(([x, y]) => poly([[x, y - 16], [x + 9, y], [x, y + 16], [x - 9, y]], '#FFE3AE', 4)).join('') + poly(c, '#2E9A62'); },
  garlic() { const b = [[-36, -280], [36, -280], [58, -160], [195, -50], [228, 90], [160, 205], [0, 240], [-160, 205], [-228, 90], [-195, -50], [-58, -160]];
    return E(b) + poly(b, '#E9CFDC') + poly([[-20, -150], [20, -150], [84, 0], [74, 190], [0, 226], [-74, 190], [-84, 0]], '#F8EAF1') + [[-110, -60, -150, 170], [110, -60, 150, 170]].map(([a, b1, c, d]) => poly([[a, b1], [c + 6, 60], [c * .8, d], [c - 6, 60]], '#B983A2', 5)).join('') + poly([[-30, -276], [30, -276], [24, -220], [-24, -220]], '#B983A2'); },
  chili() { const b = [[-60, -190], [60, -200], [130, -110], [140, 20], [100, 170], [10, 300], [-130, 390], [-60, 260], [-20, 130], [-30, 10], [-80, -80]], s = [[-70, -200], [-20, -240], [-10, -350], [40, -360], [36, -240], [76, -204], [40, -170], [-40, -160]];
    return E(b) + E(s) + poly(b, '#D92F1D') + poly([[50, -130], [84, -90], [92, 20], [60, 130], [54, 20]], '#F4694A') + poly(s, '#2E9A62'); },
  mushroom() { const cap = [[-275, 40], [-262, -80], [-160, -205], [0, -250], [160, -205], [262, -80], [275, 40], [120, 66], [-120, 66]], st = [[-86, 40], [86, 40], [104, 170], [84, 260], [-84, 260], [-104, 170]];
    return E(cap) + E(st) + poly(cap, '#A86B3C') + poly([[-215, 10], [-200, -76], [-126, -160], [0, -196], [126, -160], [200, -76], [215, 10], [90, 34], [-90, 34]], '#F1D9B4') + poly([[-180, 20], [-90, -40], [90, -40], [180, 20], [80, 40], [-80, 40]], '#7A4A28') + poly(st, '#F1D9B4') + poly([[-24, -10], [24, -10], [30, 220], [-30, 220]], '#DDBE92'); },
  radish() { const b = [[-60, -150], [60, -150], [170, -60], [185, 60], [110, 165], [30, 215], [14, 340], [-14, 340], [-30, 215], [-110, 165], [-185, 60], [-170, -60]], L = [-125, -90, -55].map((a, i) => arrow(0, -140, a * Math.PI / 180, i === 1 ? 330 : 280, 74));
    return L.map(E).join('') + E(b) + L.map((l, i) => poly(l, i === 1 ? '#3FAE6C' : '#23804D')).join('') + poly(b, '#E0407B') + poly([[-96, 160], [96, 160], [30, 215], [14, 340], [-14, 340], [-30, 215]], '#FFE6EF') + poly([[-110, -50], [-70, -90], [-50, -80], [-100, 10]], '#F58DB3'); },
  carrot() { const b = [[-140, -170], [-60, -225], [60, -225], [140, -170], [120, 20], [60, 250], [0, 420], [-60, 250], [-120, 20]], L = [-128, -90, -52].map((a, i) => arrow(0, -200, a * Math.PI / 180, i === 1 ? 300 : 260, 60));
    return L.map(E).join('') + E(b) + L.map((l, i) => poly(l, i === 1 ? '#5CC078' : '#2E9A62')).join('') + poly(b, '#F58220') + [[-130, -90, 10], [40, -20, 118], [-104, 60, -20], [10, 150, 86], [-66, 230, -6]].map(([x, y, x2]) => poly([[x, y - 9], [x2, y], [x, y + 9]], '#CF5D0C', 5)).join(''); },
  kiwi() { const o = blob(0, 0, 290, 26, .035, 8); let s = E(o) + poly(o, '#8A5A2B') + poly(blob(0, 0, 252, 26, .03, 5), '#8CC63F') + poly(blob(0, 0, 190, 20, .05, 6), '#A9DA5B');
    for (let i = 0; i < 18; i++) { const a = i / 18 * 2 * Math.PI, [x, y] = pt(0, 0, 138, a); s += `<path transform="translate(${x} ${y}) rotate(${a * 57.3})" d="M-22 0L0 -9L22 0L0 9Z" fill="#2B2320"/>`; } return s + poly(blob(0, 0, 84, 12, .08, 9), '#F4F7D0'); },
  avocado() { const f = k => [[-70, -330], [70, -330], [140, -220], [180, -60], [240, 90], [220, 230], [110, 320], [-110, 320], [-220, 230], [-240, 90], [-180, -60], [-140, -220]].map(([x, y]) => [x * k, y * k + (1 - k) * 60]);
    return E(f(1)) + poly(f(1), '#1F4D2C') + poly(f(.88), '#A9CF52') + poly(f(.74), '#EEF0A4') + poly(blob(0, 120, 122, 16, .04, 4), '#8A4B22') + poly([[-60, 70], [-20, 36], [6, 46], [-40, 96]], '#B9733F'); },
  pepper() { const r = (R, sd) => Array.from({ length: 40 }, (_, i) => { const a = i / 40 * 2 * Math.PI; return pt(0, 0, R * (1 + .13 * Math.cos(4 * a)), a); }), o = r(280), h = r(196);
    const ring = (fill, st, w) => `<path fill-rule="evenodd" d="${dee(o)}${dee(h)}" fill="${fill}" stroke="${st}" stroke-width="${w}" stroke-linejoin="round"/>`;
    return ring(EDGE, EDGE, 54) + ring('#D92F1D', '#D92F1D', 6) + `<path fill-rule="evenodd" d="${dee(r(222))}${dee(h)}" fill="#F7876C"/>` + [45, 165, 285].map(a => { const [x, y] = pt(0, 0, 170, a / 57.3); return poly(blob(x, y, 34, 8, .1, a), '#FFE3AE'); }).join(''); },
  onion() { return E(blob(0, 0, 290, 30, .03, 4)) + [[290, '#7B2D5B'], [262, '#F6E1EC'], [218, '#A8487F'], [202, '#F6E1EC'], [156, '#A8487F'], [140, '#F6E1EC'], [96, '#A8487F'], [80, '#F6E1EC'], [38, '#C77BA6']].map(([r, c], i) => poly(blob(0, 0, r, 30 - i * 2, .03, i + 4), c)).join(''); },
  cucumber() { let s = E(blob(0, 0, 250, 28, .02, 3)) + poly(blob(0, 0, 250, 28, .02, 3), '#1F6B3A') + poly(blob(0, 0, 216, 26, .025, 6), '#D3EBA3') + poly(blob(0, 0, 150, 18, .06, 7), '#B7DA7C');
    for (let i = 0; i < 9; i++) { const a = i / 9 * 2 * Math.PI, [x, y] = pt(0, 0, 98, a); s += `<path transform="translate(${x} ${y}) rotate(${a * 57.3})" d="M-32 0L0 -13L32 0L0 13Z" fill="#F7FADF"/>`; } return s; },
  egg() { const w = blob(0, 0, 270, 9, .14, 12); return poly(w, '#EBD3AE', 44) + poly(w, '#FFFAF0') + poly(blob(-8, 6, 132, 18, .03, 4), '#FFB800') + poly([[-80, -34], [-40, -76], [-12, -66], [-58, -12]], '#FFE08A'); },
  broccoli() { const st = [[-70, 20], [70, 20], [60, 150], [84, 290], [-84, 290], [-60, 150]], h = [[-170, -10, 118], [170, -10, 118], [-95, -130, 130], [95, -130, 130], [0, -30, 140]];
    return E(st) + h.map(([x, y, r], i) => E(blob(x, y, r, 12, .1, i + 3))).join('') + poly(st, '#A6D06A') + h.map(([x, y, r], i) => poly(blob(x, y, r, 12, .1, i + 3), i % 2 ? '#2B8A4E' : '#3DA862')).join('') + h.map(([x, y], i) => poly(blob(x - 26, y - 34, 40, 8, .1, i + 9), '#66C684')).join(''); },
  cheese() { const o = [[-280, 60], [210, -190], [290, -60], [290, 190], [-280, 190]];
    return E(o) + poly([[-280, 60], [290, -40], [290, 190], [-280, 190]], '#FFC42E') + poly([[-280, 60], [210, -190], [290, -40]], '#FFE08A') + [[-150, 120, 44], [40, 80, 56], [190, 130, 40], [-40, 170, 26]].map(([x, y, r], i) => poly(blob(x, y, r, 10, .06, i + 2), '#E09A12')).join(''); },
  corn() { const b = [[-100, 220], [-125, 40], [-110, -140], [-60, -270], [0, -320], [60, -270], [110, -140], [125, 40], [100, 220]], l = [[-30, 340], [-190, 210], [-230, 0], [-190, -90], [-90, 80], [0, 220]], r = l.map(([x, y]) => [-x, y]);
    let k = ''; for (let y = -230; y < 200; y += 58) { const w = y < -190 ? 1 : y < -120 ? 1.5 : 2; for (let x = -w; x <= w; x++) k += poly(blob(x * 46, y + (Math.abs(x) % 2 ? 6 : 0), 21, 7, .08, 5 + x), '#FFE27A', 4); }
    return E(b) + E(l) + E(r) + poly(b, '#F5AE14') + k + poly(l, '#2E9A62') + poly(r, '#4FAE5C'); },
  bread() { const b = [[-250, 230], [-240, -40], [-290, -110], [-270, -210], [-160, -262], [160, -262], [270, -210], [290, -110], [240, -40], [250, 230]];
    return E(b) + poly(b, '#B9702E') + poly(b.map(([x, y]) => [x * .85, y * .85]), '#F6D9A2') + [[-110, -90], [60, -130], [130, 20], [-60, 50], [20, 130], [-140, 140]].map(([x, y]) => poly([[x - 26, y], [x, y - 9], [x + 26, y], [x, y + 9]], '#DDB373', 5)).join(''); },
};
const F = (n, x, y, s = 1, r = 0) => put(x, y, s, r, FOODS[n]());
// One strip runs behind all frames; frame n shows x from (n-1)*1320 to n*1320, so seams always meet. No food appears twice.
// front = pieces that sit over the phone. Nothing sits above y = 1000 (headlines and logos).
function food(front, frame) {
  const garlic = F('garlic', 2650, 2660, .95, 14), chili = F('chili', 3965, 2560, .95, 24), radish = F('radish', 6600, 2560, .85, -24);
  if (front) return (frame === 3 ? garlic : '') + (frame === 4 ? chili : '') + (frame === 5 ? radish : '');
  return (frame === 3 ? '' : garlic) + (frame === 4 ? '' : chili) + (frame === 5 ? '' : radish)
    + F('peas', -10, 2640, 1, -58) + lemon(1330, 1700, 520, 100) + F('strawberry', 1330, 2560, .82, 14)
    + tomato(2645, 1560, 480, { rot: 12 })
    + leaf(3960, 1700, 620, -122) + leaf(3950, 1720, 600, -42) + leaf(3950, 1690, 560, -166, '#1F8451')
    + berry(5235, 1330, 110, 10) + berry(5310, 1510, 140, 70, 8) + berry(5215, 1690, 86, 30, 11)
    + F('mushroom', 6600, 1500, 1.15, 16) + F('carrot', 7920, 1500, 1.15, 24) + F('kiwi', 7915, 2520, .82)
    + F('avocado', 9240, 1500, 1.15, -18) + F('pepper', 9245, 2560, .85, 20)
    + F('onion', 10560, 1420, 1.2) + F('cucumber', 10560, 2480, .95) + F('egg', 11880, 1400, 1.2, 10) + F('broccoli', 11880, 2700, .95, -12)
    + F('cheese', 13080, 1180, .95, 12) + F('corn', 13110, 1790, .95, 28) + F('bread', 12860, 2760, .95, 14);
}
