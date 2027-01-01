// The tools every cut-paper food is made with. A food is a list of pieces, back to front; a piece is one sheet of colored paper:
// an outline cut with scissors, and sometimes holes that show whatever lies under it. Drawn around 0,0 in an 860-unit box.

/** The paper drawer. Foods use only these sheets. */
export const C = {
  white: 'FFFBF1', cream: 'FFF0D2', butter: 'FFE08A', lemon: 'FFC42E', amber: 'F2A21E', orange: 'EE7F22', coral: 'F0694A', tomato: 'D5341F', brick: 'A3281B',
  salmon: 'F79A7E', blush: 'FBD3CC', pink: 'F295B0', beet: 'BE2C62', plum: '741F4A', lilac: 'C9B2DC',
  celery: 'DCE696', lime: 'A8C840', leaf: '4AA356', basil: '1C7046', pine: '0F4630',
  sky: '8FC7E8', blue: '3C7FB8', navy: '233479', steel: 'C8D4DA', slate: '66757F',
  biscuit: 'F3CF93', toast: 'DF9F50', crust: 'BD6C2A', brown: '87451F', bark: '532A17', ink: '33190B',
};

const sub = (a, b) => [a[0] - b[0], a[1] - b[1]], len = v => Math.hypot(v[0], v[1]), mix = (a, b, t) => [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t];
export const rng = seed => { let s = seed * 7919 % 2147483647 || 1; for (let i = 0; i < 3; i++) s = s * 16807 % 2147483647; return () => (s = s * 16807 % 2147483647) / 2147483647; };

/** Scissors pass smoothly through a point, or stop and turn at one marked as a corner. Between two corners the cut is straight. */
function curve(points, closed = true) {
  const n = points.length, at = i => points[(i + n) % n], segments = [];
  const tangent = i => {
    if (!closed && (i === 0 || i === n - 1)) return null;
    const p = at(i); if (p[2]) return null;
    const a = sub(p, at(i - 1)), b = sub(at(i + 1), p), la = len(a) || 1, lb = len(b) || 1;
    const t = [a[0] / la * lb + b[0] / lb * la, a[1] / la * lb + b[1] / lb * la], l = len(t) || 1;
    return [t[0] / l, t[1] / l];
  };
  for (let i = 0; i < (closed ? n : n - 1); i++) {
    const p = at(i), q = at(i + 1), d = len(sub(q, p)), a = tangent(i), b = tangent(closed ? (i + 1) % n : i + 1);
    let c1 = a && [p[0] + a[0] * d * .38, p[1] + a[1] * d * .38], c2 = b && [q[0] - b[0] * d * .38, q[1] - b[1] * d * .38];
    c1 ??= mix(p, c2 ?? q, .36); c2 ??= mix(q, c1, .36);
    segments.push([...c1, ...c2, q[0], q[1]]);
  }
  return { start: [points[0][0], points[0][1]], segments, closed };
}
/** An outline from "x,y x,y! ...", where ! marks a corner. */
export const cut = text => curve(read(text));
const read = text => text.trim().split(/\s+/).map(p => { const [x, y] = p.replace('!', '').split(',').map(Number); return [x, y, p.endsWith('!')]; });
/** Straight cuts only. */
export const snip = text => curve(read(text).map(([x, y]) => [x, y, true]));

export function sample(c, per = 12) {
  const out = []; let p = c.start;
  for (const s of c.segments) { for (let i = 0; i < per; i++) { const t = i / per, u = 1 - t;
    out.push([u ** 3 * p[0] + 3 * u * u * t * s[0] + 3 * u * t * t * s[2] + t ** 3 * s[4], u ** 3 * p[1] + 3 * u * u * t * s[1] + 3 * u * t * t * s[3] + t ** 3 * s[5]]); } p = [s[4], s[5]]; }
  if (!c.closed) out.push(p);
  return out;
}
function along(points, closed) {
  const at = [0]; for (let i = 1; i < points.length + (closed ? 1 : 0); i++) at.push(at[i - 1] + len(sub(points[i % points.length], points[i - 1])));
  const total = at.at(-1);
  return { total, point(d) { d = closed ? (d % total + total) % total : Math.max(0, Math.min(total, d)); let i = 1; while (i < at.length - 1 && at[i] < d) i++;
    const a = points[i - 1], b = points[i % points.length], t = (d - at[i - 1]) / (at[i] - at[i - 1] || 1), v = sub(b, a), l = len(v) || 1; return { p: mix(a, b, t), n: [v[1] / l, -v[0] / l] }; } };
}

/** A round cut by hand: a little flat in one place, a little full in another. */
export function round(x, y, rx, { ry = rx, rot = 0, seed = 1, wob = .028, n = 8 } = {}) {
  const R = rng(seed), turn = R() * 6.28, a = rot * Math.PI / 180;
  return curve(Array.from({ length: n }, (_, i) => {
    const t = turn + (i + (R() - .5) * .25) / n * 2 * Math.PI, k = 1 + (R() - .5) * 2 * wob, u = Math.cos(t) * rx * k, v = Math.sin(t) * ry * k;
    return [x + u * Math.cos(a) - v * Math.sin(a), y + u * Math.sin(a) + v * Math.cos(a)];
  }));
}
/** A strip with cut ends following a line, wider in some places than others. */
export function strip(text, width, { seed = 1, taper = 1, taper0 = 1, step = 60, vary = .12 } = {}) {
  const path = along(sample(curve(read(text), false), 14), false), R = rng(seed), n = Math.max(2, Math.round(path.total / step)), a = [], b = [];
  for (let i = 0; i <= n; i++) {
    const t = i / n, { p, n: m } = path.point(path.total * t), end = i === 0 || i === n;
    const w = width / 2 * (taper0 + (1 - taper0) * Math.min(1, t * 3)) * (1 + (taper - 1) * Math.max(0, t * 1.5 - .5)) * (1 + (R() - .5) * 2 * vary), slant = end ? (R() - .5) * width * .25 : 0;
    a.push([p[0] + m[0] * w + m[1] * slant, p[1] + m[1] * w - m[0] * slant, end]); b.unshift([p[0] - m[0] * w - m[1] * slant, p[1] - m[1] * w + m[0] * slant, end]);
  }
  return curve([...a, ...b]);
}
/** A leaf, a seed or a slit: two cuts that meet in points. `bend` bows it to one side. */
export function blade(x, y, length, width, rot = 0, bend = 0) {
  const w = width / 2, a = rot * Math.PI / 180, c = Math.cos(a), s = Math.sin(a), b = bend * length;
  return curve([[0, 0, true], [length * .3, -w * .86 - b * .8], [length * .62, -w * .8 - b * .9], [length, 0, true], [length * .66, w * .72 - b * .9], [length * .32, w - b * .8]]
    .map(([u, v, k]) => [x + u * c - v * s, y + u * s + v * c, k]));
}
/** The same outline with its edge cut in scallops or teeth, each a different size. */
export function scallop(c, count, depth, { seed = 1, sharp = false, vary = .5, peak = .5 } = {}) {
  const path = along(area(c) > 0 ? sample(c) : sample(c).reverse(), true), R = rng(seed), stops = []; let d = 0;
  for (let i = 0; i < count; i++) { stops.push(d); d += 1 + (R() - .5) * vary * 2; }
  const out = [];
  stops.forEach((s, i) => {
    const from = s / d * path.total, to = (stops[i + 1] ?? d) / d * path.total, k = depth * (.75 + R() * .5), v = path.point(from), m = path.point(from + (to - from) * peak);
    out.push([v.p[0] - v.n[0] * k * .5, v.p[1] - v.n[1] * k * .5, true]);
    if (sharp) out.push([m.p[0] + m.n[0] * k * .5, m.p[1] + m.n[1] * k * .5, true]);
    else for (const f of [.25, .75]) { const q = path.point(from + (to - from) * f); out.push([q.p[0] + q.n[0] * k * .5, q.p[1] + q.n[1] * k * .5]); }
  });
  return curve(out);
}
/** A point `r` from `x, y` at `degrees`, for laying things around a round. */
export const polar = (x, y, r, degrees) => [x + r * Math.cos(degrees * Math.PI / 180), y + r * Math.sin(degrees * Math.PI / 180)];
/** Moves, turns, scales or flips an outline, a piece or a whole list of them. */
export function at(thing, x, y, rot = 0, scale = 1, flip = 1) {
  if (Array.isArray(thing)) return thing.map(t => at(t, x, y, rot, scale, flip));
  const a = rot * Math.PI / 180, c = Math.cos(a) * scale, s = Math.sin(a) * scale, f = (u, v) => [x + u * flip * c - v * s, y + u * flip * s + v * c];
  if (thing.outline) return { ...thing, outline: at(thing.outline, x, y, rot, scale, flip), holes: at(thing.holes, x, y, rot, scale, flip) };
  return { ...thing, start: f(...thing.start), segments: thing.segments.map(g => [...f(g[0], g[1]), ...f(g[2], g[3]), ...f(g[4], g[5])]) };
}
/** One sheet of paper. `flat` pieces are glued down: no shadow of their own. */
export const sheet = (color, outline, holes = [], { flat = false } = {}) => ({ color, outline, holes: [holes].flat(), flat });

// Output

const area = c => { const p = sample(c, 6); return p.reduce((s, q, i) => { const r = p[(i + 1) % p.length]; return s + q[0] * r[1] - r[0] * q[1]; }, 0) / 2; };
function reversed(c) {
  const ends = [c.start, ...c.segments.map(s => [s[4], s[5]])], out = [];
  for (let i = c.segments.length - 1; i >= 0; i--) { const s = c.segments[i]; out.push([s[2], s[3], s[0], s[1], ...ends[i]]); }
  return { start: ends.at(-1), segments: out, closed: c.closed };
}
/** Path text with outlines wound one way and holes the other, so every piece of a food can be filled as one shape: its silhouette. */
export function pathText({ outline, holes }) {
  const num = v => String(Math.round(v)), one = (c, positive) => { const d = (area(c) > 0) === positive ? c : reversed(c);
    let p = d.start.map(Math.round); return `M${p[0]} ${p[1]}` + d.segments.map(s => { const r = s.map(Math.round), a = p; p = [r[4], r[5]];
      const straight = (x, y) => Math.abs((x - a[0]) * (r[5] - a[1]) - (y - a[1]) * (r[4] - a[0])) <= Math.hypot(r[4] - a[0], r[5] - a[1]) * 1.2;
      return straight(r[0], r[1]) && straight(r[2], r[3]) ? `L${r[4]} ${r[5]}` : `C${r.map(num).join(' ')}`; }).join(''); };
  return [one(outline, true), ...holes.map(h => one(h, false))].join('');
}
