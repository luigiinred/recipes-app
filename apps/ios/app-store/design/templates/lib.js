const C = window.CONFIG, NS = 'http://www.w3.org/2000/svg';
const stage = document.getElementById('stage');
const html = (s, parent = stage) => { const t = document.createElement('template'); t.innerHTML = s.trim(); const e = t.content.firstChild; parent.appendChild(e); return e; };
const ctx = document.createElement('canvas').getContext('2d');

// Places text by its ink box: x is the left edge of the ink, y the baseline, w the fitted ink width (or s a font size).
function lettering({ t, f, x, y, w, s, c, r = 0, weight = 400, italic = false, ls = 0 }) {
  const style = `${italic ? 'italic ' : ''}${weight}`;
  ctx.font = `${style} 200px "${f}"`; ctx.letterSpacing = `${ls * 200}px`;
  const m = ctx.measureText(t), ink = m.actualBoundingBoxLeft + m.actualBoundingBoxRight - ls * 200;
  const size = s || 200 * w / ink, left = x + m.actualBoundingBoxLeft * size / 200;
  html(`<svg class="fill" viewBox="0 0 1320 2868"><text x="${left}" y="${y}" fill="${c}" transform="rotate(${r} ${x} ${y})" style="font:${style} ${size}px '${f}';letter-spacing:${ls}em">${t.replace('&', '&amp;')}</text></svg>`);
  return ink * size / 200;
}

// Largest font size at which a line's ink stays within w.
function fit(t, { f, weight = 400, ls = 0 }, w) {
  ctx.font = `${weight} 200px "${f}"`; ctx.letterSpacing = `${ls * 200}px`;
  const m = ctx.measureText(t); return 200 * w / (m.actualBoundingBoxLeft + m.actualBoundingBoxRight);
}

const statusBar = (c, show) => `<svg class="status" viewBox="0 0 402 60"><g ${show ? '' : 'display="none"'} fill="${c}"><text x="52" y="41" style="font:600 17px 'SF'">9:41</text>
<rect x="306" y="35" width="3.2" height="5" rx="1"/><rect x="311" y="32.6" width="3.2" height="7.4" rx="1"/><rect x="316" y="30" width="3.2" height="10" rx="1"/><rect x="321" y="27.4" width="3.2" height="12.6" rx="1"/>
<path d="M337.500 40l-2.600-2.700a3.700 3.700 0 0 1 5.200 0zM332.900 35.200a6.500 6.500 0 0 1 9.200 0l-1.500 1.600a4.400 4.400 0 0 0-6.200 0zM330 32.200a10.600 10.600 0 0 1 15 0l-1.500 1.600a8.500 8.500 0 0 0-12 0z"/>
<rect x="351.500" y="28" width="22" height="11.500" rx="3.600" fill="none" stroke="${c}" stroke-opacity=".4"/><rect x="353" y="29.500" width="19" height="8.500" rx="2.300"/><path d="M375 32v3.600c1-.3 1.500-1 1.500-1.800s-.5-1.500-1.500-1.800z" opacity=".45"/></g>
<rect x="139" y="13" width="124" height="36" rx="18" fill="#000"/></svg>`;

function phone(screen, { x, y, w, rot = 0, status = true }, kind = 'metal') {
  return html(`<div class="phone ${kind}" style="left:${x}px;top:${y}px;width:${w}px;--w:${w}px;transform:rotate(${rot}deg)"><div class="screen"><img src="../${C.screens[screen]}">${statusBar('#000', status)}</div></div>`);
}
function callout({ crop, x, y, w, rot = 0 }) {
  const [src, cx, cy, cw, ch, r] = C.crops[crop], k = w / cw;
  html(`<div class="callout" style="left:${x}px;top:${y}px;width:${w}px;height:${ch * k}px;border-radius:${r * k}px;transform:rotate(${rot}deg)"><img src="../${src}" style="width:${(cx || cy ? 1206 : cw) * k}px;left:${-cx * k}px;top:${-cy * k}px"></div>`);
}
const globe = `<svg viewBox="0 0 100 100" fill="none" stroke="#2b2320" stroke-width="6"><circle cx="50" cy="50" r="42"/><ellipse cx="50" cy="50" rx="19" ry="42"/><path d="M8 50h84M15 28h70M15 72h70"/></svg>`;
function logos(y, cls = '') {
  html(`<div class="logos ${cls}" style="top:${y}px">${C.logos.map(l => `<span class="${l}">${l === 'web' ? globe : `<img src="../logos/${l}.png">`}</span>`).join('')}</div>`);
}
async function ready(fonts) { await Promise.all(fonts.map(f => document.fonts.load(f, 'Aa'))); }
const decodeAll = () => Promise.all([...document.images].map(i => i.decode()).concat([...document.querySelectorAll('image')].map(i => { const m = new Image(); m.src = i.getAttribute('href'); return m.decode(); })));

// Two app icons with sync arrows between them.
function pair({ y, size, left, right }) {
  const tile = ([src, bg, k], x) => html(`<div style="position:absolute;left:${x}px;top:${y}px;width:${size}px;height:${size}px;border-radius:${size * .225}px;background:${bg};overflow:hidden;display:grid;place-items:center;box-shadow:0 24px 60px rgba(10,10,50,.35)"><img src="../${src}" style="width:${size * k}px;height:${size * k}px"></div>`);
  const x1 = 200, x2 = 1320 - 200 - size, mid = 660, cy = y + size / 2, L = 82;
  const arrow = (dy, d) => `<path d="M${mid - d * L} ${cy + dy}H${mid + d * L}M${mid + d * (L - 44)} ${cy + dy - 44}L${mid + d * L} ${cy + dy}L${mid + d * (L - 44)} ${cy + dy + 44}"/>`;
  html(`<svg class="fill" viewBox="0 0 1320 2868" fill="none" stroke="#FFF6E6" stroke-width="26" stroke-linecap="round" stroke-linejoin="round">${arrow(-58, 1)}${arrow(58, -1)}</svg>`);
  tile(left, x1); tile(right, x2);
}

// Closing frame: the app icon, with the other icon choices under it.
function closing() {
  const tile = (id, x, y, s) => html(`<img src="../icons/${id}.png" style="position:absolute;left:${x}px;top:${y}px;width:${s}px;height:${s}px;border-radius:${s * .225}px;box-shadow:0 24px 60px rgba(10,10,50,.35)">`);
  tile('n-pot', 300, 1010, 720);
  ['l-pan-edge', 't-shakshuka', 'u-pizza', 'v-ramen', 'x-pancakes', 'y-cherry-pie', 'z-salad', 'a-tomato-slice'].forEach((id, i) => tile(id, 104 + (i % 4) * 288, 1990 + Math.floor(i / 4) * 300, 248));
}
