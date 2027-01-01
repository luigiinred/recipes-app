// The app icons, cut from the same paper as the foods. Each is drawn around 0,0 in the 1024-unit icon square and may run off its edges.
// Without color, and on the black ground of dark mode, a shape shows only by how light it is, so no outer shape is darker than brick.
import { C, at, blade, cut, pathText, polar, round, scallop, sheet, snip, strip } from './foods/paper.mjs';

/** The pot's lid, brighter than any red in the foods. */
const LID = 'F4543C';

const wedge = (from, to, inner, outer) => { const m = (from + to) / 2, p = (r, a) => polar(0, 0, r, a).map(Math.round).join(',');
  return cut(`${p(inner, m)}! ${p(outer * .82, from)} ${p(outer, from + (m - from) * .55)} ${p(outer * 1.02, m)} ${p(outer, to - (to - m) * .55)} ${p(outer * .82, to)}`); };

/** By the name of each choice in the app. */
export const icons = {
  Pot: { ground: 'FFC42E', pieces: () => [
    sheet(C.tomato, cut('-340,70! -430,56 -486,84 -492,140 -440,176 -340,168!')), sheet(C.tomato, cut('340,62! 430,50 484,76 492,132 444,170 340,160!')),
    sheet(C.tomato, cut('-372,-40! 372,-50! 392,140 384,340 350,600! -346,600! -384,340 -390,140')),
    sheet(C.ink, cut('-74,-250! -98,-330 -56,-392 10,-402 70,-388 100,-328 78,-250!')),
    sheet(LID, cut('-416,-34! -398,-130 -284,-226 -124,-270 20,-278 172,-262 312,-206 402,-120 420,-42!')),
    sheet(C.brick, cut('-438,-52! 436,-64! 442,8! -432,22!')),
  ] },
  FryingPan: { ground: 'E23D28', pieces: () => [
    sheet(C.slate, strip('-90,-90 -420,-420 -620,-620', 150, { seed: 3, vary: .04, step: 300 })),
    sheet(C.steel, round(104, 104, 488, { seed: 4, wob: .01, n: 10 })), sheet(C.slate, round(106, 108, 396, { seed: 6, wob: .012, n: 10 })),
    sheet(C.white, at(cut('-20,-176 110,-214 216,-150 270,-60 350,20 330,150 220,190 170,300 30,322 -60,240 -180,210 -214,90 -150,0 -130,-110'), 14, 20)), sheet(C.lemon, round(90, 82, 128, { seed: 5 })),
  ] },
  EggsInSauce: { ground: '3448B8', pieces: () => [
    sheet(C.amber, strip('120,-120 420,-420 640,-640', 150, { seed: 5, vary: .04, step: 300 })),
    sheet(C.amber, round(-110, 110, 462, { seed: 7, wob: .01, n: 10 })), sheet(C.tomato, round(-110, 112, 386, { seed: 9, wob: .015, n: 10 })),
    ...[[-236, -56, 152, 3, 20], [88, 76, 160, 9, -50], [-190, 276, 142, 6, 80]].flatMap(([x, y, r, seed, rot]) => [sheet(C.white, round(x, y, r, { seed, rot, wob: .09 })), sheet(C.lemon, round(x + 6, y - 4, 66, { seed: seed + 2 }))]),
    sheet(C.leaf, blade(-60, -130, 190, 98, -12, .1)),
  ] },
  Pizza: { ground: '14714A', pieces: () => at([
    sheet(C.lemon, cut('-360,-250! 0,-300 370,-240! 290,-30 226,80 230,210 176,246 134,190 110,232! 0,500! -130,200 -250,-20')),
    sheet(C.toast, cut('-440,-236 -410,-370 -210,-436 20,-454 260,-430 430,-340 440,-214 330,-196 180,-246 0,-262 -190,-240 -340,-180')),
    sheet(C.tomato, round(-134, -92, 104, { seed: 3 })), sheet(C.tomato, round(152, -70, 98, { seed: 5 })), sheet(C.tomato, round(4, 170, 96, { seed: 7 })), sheet(C.leaf, blade(-60, 50, 190, 96, -24, .1)),
  ], 10, -6, -12, .95) },
  Ramen: { ground: '12908C', pieces: () => at([
    sheet(C.bark, strip('-256,-344 140,-382 600,-420', 54, { seed: 3, vary: .04, step: 400 })),
    sheet(C.butter, cut('-300,40! -310,-30 -230,-90 -110,-70 -20,-104 80,-84 170,-112 260,-86 320,-20 330,40!')),
    sheet(C.butter, cut('-112,60! -66,-90 -92,-230 -84,-330 -90,-408! -40,-424 8,-418! 2,-330 0,-230 22,-90 -16,60!')),
    sheet(C.cream, cut('28,60! 56,-90 34,-230 48,-330 40,-420! 84,-438 126,-430! 128,-330 118,-230 142,-90 120,60!')),
    sheet(C.butter, cut('170,60! 184,-90 158,-230 172,-330 160,-430! 212,-446 262,-438! 256,-330 250,-230 274,-90 262,60!')),
    sheet(C.white, cut('-330,70! -350,-50 -300,-150 -206,-170 -120,-120 -90,0 -110,70!')), sheet(C.amber, round(-216, -36, 66, { seed: 4 })),
    sheet(C.bark, strip('-236,-240 150,-276 600,-292', 54, { seed: 5, vary: .04, step: 400 })),
    sheet(C.tomato, cut('-440,24! 440,10! 420,190 320,330 190,404! 180,470! -170,476! -184,406! -320,334 -420,190')), sheet(C.white, cut('-431,100! 432,86! 418,160! -416,176!'), [], { flat: true }),
  ], 0, -4, 0, .96) },
  Pancakes: { ground: '7B4BB0', pieces: () => at([
    sheet(C.white, cut('-480,300 -300,250 0,240 300,246 484,296 360,384 0,414 -350,390')),
    ...[[230, 10], [96, -22], [-40, 16]].map(([y, x], i) => sheet(i % 2 ? C.biscuit : C.toast, cut(`${-390 + x},${y - 20} ${-360 + x},${y + 70} 0,${y + 116} ${360 + x},${y + 64} ${396 + x},${y - 30} ${310 + x},${y - 100} 0,${y - 124} ${-320 + x},${y - 94}`))),
    sheet(C.crust, cut('-350,-90 -230,-176 20,-204 280,-170 374,-86 290,-10 30,26 -250,-10')),
    sheet(C.brown, cut('-250,-90 -130,-152 80,-160 240,-110 290,-30 276,150 214,176 176,110 164,20 80,4 40,30 44,270 -10,306 -58,262 -66,30 -190,-10')),
    sheet(C.butter, snip('-96,-206 78,-250 130,-112 -54,-66')),
  ], 0, -46, 0, .97) },
  CherryPie: { ground: '8FD0F2', pieces: () => at([
    sheet(C.crust, round(0, 0, 400, { seed: 3, wob: .01 })), sheet(C.beet, round(0, 0, 350, { seed: 6, wob: .01 })),
    ...[-188, 6, 196].map((y, i) => { const r = Math.sqrt(362 ** 2 - y * y); return sheet(C.toast, strip(`${-r},${y - 14} 0,${y + 8} ${r},${y - 8}`, 112, { seed: i + 2, vary: .06, step: 120 })); }),
    ...[-184, 8, 196].map((x, i) => { const r = Math.sqrt(362 ** 2 - x * x); return sheet(C.biscuit, strip(`${x - 10},${-r} ${x + 8},0 ${x - 8},${r}`, 112, { seed: i + 7, vary: .06, step: 120 })); }),
    sheet(C.crust, scallop(round(0, 0, 440, { seed: 3, wob: .01 }), 22, 52, { seed: 5, vary: .2 }), round(0, 0, 332, { seed: 8, wob: .012 })),
  ], 0, 0, 14, 1.02) },
  Salad: { ground: 'F8A6B6', pieces: () => {
    const leaf = (color, x, y, turn, size, seed) => [sheet(color, at(scallop(cut('0,200! -150,60 -170,-160 -90,-320 40,-340 150,-200 150,40'), 10, 62, { seed }), x, y, turn, size), at([blade(0, 150, 400, 34, -91)], x, y, turn, size))];
    return [...leaf(C.basil, -190, -10, -34, .9, 4), ...leaf(C.leaf, 190, -14, 33, .9, 7), ...leaf(C.lime, 10, -96, -3, .96, 9),
      sheet(C.tomato, round(-150, 20, 160, { seed: 5 })),
      sheet(C.toast, cut('-470,50! -200,96 60,100 470,40! 440,220 330,370 190,450! -180,456! -326,374 -446,224'))]; } },
  Tomato: { ground: 'F5912E', pieces: () => at([
    sheet(C.tomato, cut('-80,-410 140,-402 350,-254 416,-26 358,226 174,386 -94,402 -314,286 -416,80 -384,-174 -254,-336')),
    sheet(C.salmon, cut('-70,-350 126,-342 296,-216 356,-20 304,194 146,328 -82,342 -268,242 -354,66 -326,-150 -214,-288')),
    ...[[-122, -60], [-50, 12], [22, 84], [94, 156], [166, 228]].map(([a, b], i) => sheet(C.brick, wedge(a + 3, b - 3, 84, 290 - i % 2 * 14))),
    ...[[-104, 200], [-80, 226], [-34, 222], [-8, 190], [40, 206], [66, 224], [112, 226], [138, 196], [182, 200], [210, 222]].map(([a, r], i) => sheet(C.butter, blade(...polar(0, 0, r, a), 78 - i % 3 * 8, 40, a + 180 + i % 4 * 12), [], { flat: true })),
  ], 0, 0, 8, 1.06) },
  SavedTomato: { ground: 'BDE8C9', pieces: () => [
    sheet(C.tomato, cut('-20,-236 140,-286 310,-220 404,-60 394,140 290,320 120,410 -60,414 -250,350 -380,190 -410,0 -340,-170 -180,-270')),
    sheet(C.white, cut('20,-200! 246,-206! 254,270! 138,160! 26,280!')),
    { gray: 'DEDEDE', ...sheet(C.basil, cut('-20,-250! -36,-350 -14,-440! 64,-446! 60,-340 76,-262! 180,-330 330,-310! 236,-226 196,-176! 250,-130 284,-40! 150,-84 80,-150! 40,-80 20,30! -50,-60 -56,-160! -170,-110 -280,-90! -220,-190 -140,-226! -210,-280 -240,-340! -120,-320')) },
  ] },
};

const edge = [-5, -7], inner = [8, 11], lift = [12, 16];
/** Papers that would vanish on dark mode's black ground. */
const onBlack = { [C.ink]: C.crust, [C.bark]: C.crust };
/** Tinted and clear icons keep only how light a paper is, so the darkest are raised clear of the ground. */
const gray = hex => { const [r, g, b] = [0, 2, 4].map(i => parseInt(hex.slice(i, i + 2), 16) / 255), light = .2126 * r + .7152 * g + .0722 * b;
  return Math.round(255 * (.52 + .48 * light)).toString(16).padStart(2, '0').repeat(3); };

/** The one opaque layer of an `.icon` package: paper shadows and hairline edges, and no ground. `mode` is '', 'dark' or 'tinted'. */
export function iconLayer(sheets, mode = '') {
  const pieces = sheets.map(p => ({ ...p, color: mode === 'tinted' ? p.gray ?? gray(p.color) : mode === 'dark' ? onBlack[p.color] ?? p.color : p.color }));
  const d = pieces.map(pathText), shade = `fill="#190A05" fill-opacity="${mode === 'tinted' ? .4 : .26}"`, move = ([x, y]) => `transform="translate(${x} ${y})"`;
  const body = d.map((p, i) => pieces[i].flat ? `<path d="${p}" fill="#${pieces[i].color}"/>`
    : `${i ? `<g clip-path="url(#all)"><path ${move(inner)} d="${p}" ${shade}/></g>` : ''}<path ${move(edge)} d="${p}" fill="#${C.white}"/><path d="${p}" fill="#${pieces[i].color}"/>`).join('');
  return `<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024"><defs><clipPath id="all"><path d="${d.join('')}"/></clipPath></defs>`
    + `<g transform="translate(512 512)"><path ${move(lift)} d="${d.join('')}" ${shade}/>${body}</g></svg>`;
}
