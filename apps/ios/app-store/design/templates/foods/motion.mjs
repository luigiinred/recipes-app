// The pieces that move while the app works: fruit whole and cut on the same round, a pot and a pan in parts, and a carrot with its knife.
import { foods } from './index.mjs';
import { C, at, blade, cut, pathText, polar, round, scallop, sheet, strip } from './paper.mjs';

const flat = { flat: true };
const food = (name, scale) => at(foods[name].pieces(), 0, 0, 0, scale);

const segment = (count, reach, i, width = .4) => {
  const a = 14 + i * 360 / count + i % 3 * 3, h = 360 / count * width;
  const p = (r, turn) => polar(0, 0, r, a + turn).map(v => v.toFixed(1)).join(',');
  return cut(`${p(reach * .13, 0)}! ${p(reach * .6, -h)} ${p(reach * .95, -h * .8)} ${p(reach, h * .2)} ${p(reach * .93, h * .9)} ${p(reach * .55, h)}`);
};
const citrus = (rind, flesh, count, seed) => [
  sheet(rind, round(0, 0, 330, { seed })), sheet(C.white, round(-2, -2, 292, { seed: seed + 2 })),
  ...Array.from({ length: count }, (_, i) => sheet(flesh, segment(count, 262, i))),
];

const oval = (cx, cy, rx, ry, seed = 1) => round(cx, cy, rx, { ry, seed, wob: .006, n: 10 });
/** The front of a pot or pan: its rim's near half, then its sides. */
const front = (cx, cy, rx, ry, sides) => cut(Array.from({ length: 9 }, (_, i) => {
  const a = (180 - 22.5 * i) * Math.PI / 180;
  return `${(cx + Math.cos(a) * rx).toFixed(1)},${(cy + Math.sin(a) * ry).toFixed(1)}${i % 8 ? '' : '!'}`;
}).join(' ') + sides);
const spiral = (from, start, turn, end, width) => strip(Array.from({ length: 12 }, (_, i) => {
  const t = i / 11, a = (from - turn * t) * Math.PI / 180, r = start + (end - start) * t ** .9;
  return `${(Math.cos(a) * r).toFixed(1)},${(Math.sin(a) * r).toFixed(1)}`;
}).join(' '), width, { seed: 5, taper: .18, taper0: .5, step: 50, vary: .08 });

export const motion = {
  orange: [
    sheet(C.orange, round(0, 14, 330, { seed: 4 })), sheet(C.amber, blade(-190, -90, 150, 30, -52, .14), [], flat),
    sheet(C.leaf, blade(-6, -296, 250, 120, -16, .1), [blade(40, -308, 160, 15, -16, .12)])],
  orangeCut: citrus(C.orange, C.amber, 8, 4),
  lemon: [
    sheet(C.lemon, cut('-400,10! -320,-60 -240,-200 0,-290 236,-210 320,-70 404,-6! 330,74 240,214 10,292 -230,216 -322,80')),
    sheet(C.butter, blade(-180, -130, 200, 34, -34, .12), [], flat)],
  lemonCut: citrus(C.lemon, C.butter, 7, 3),
  lime: [
    sheet(C.leaf, cut('-390,6! -316,-66 -240,-200 0,-288 236,-210 318,-72 392,-4! 330,74 240,212 10,290 -230,214 -320,80')),
    sheet(C.lime, blade(-180, -130, 200, 34, -34, .12), [], flat)],
  limeCut: citrus(C.leaf, C.lime, 8, 5),
  tomato: [
    sheet(C.tomato, cut('-60,-300 110,-292 262,-186 326,-20 280,170 130,290 -70,302 -246,214 -326,60 -292,-130 -190,-246')),
    sheet(C.coral, blade(-226, -20, 150, 36, -62, .14), [], flat),
    sheet(C.basil, cut('-16,-262 -30,-340 -40,-392! 24,-396! 34,-330 40,-262 130,-290 236,-254! 160,-206 200,-110! 96,-160 30,-90! -10,-164 -96,-84! -98,-172 -206,-120! -150,-210 -214,-262! -110,-282'))],
  tomatoCut: food('tomato', 1.02),
  watermelon: [
    sheet(C.basil, round(0, 0, 330, { seed: 6 })),
    ...['-190,-214 -250,0 -196,206', '-70,-300 -112,0 -72,300', '66,-300 104,0 70,300', '190,-214 244,0 196,206'].map((line, i) =>
      sheet(C.lime, strip(line, 34, { seed: i + 2, taper: .3, taper0: .3, vary: .34, step: 46 }), [], flat))],
  watermelonCut: [
    sheet(C.basil, round(0, 0, 330, { seed: 6 })), sheet(C.celery, round(-1, -1, 300, { seed: 4 })),
    sheet(C.tomato, round(-2, -2, 262, { seed: 9 }), [[-120, -90], [10, -150], [120, -80], [-170, 40], [-50, 10], [70, 30], [176, 60], [-90, 140], [30, 160], [120, 150]]
      .map(([x, y], i) => blade(x, y, 46, 26, Math.atan2(y, x) * 57 + i % 3 * 12)))],

  potBack: [sheet(C.navy, oval(0, -18, 300, 88, 3))],
  potRim: [sheet(C.navy, oval(0, -20, 320, 98, 2), oval(0, -18, 288, 80, 3))],
  broth: [sheet(C.orange, oval(0, 18, 272, 76, 4))],
  potFront: [sheet(C.blue, front(0, -16, 304, 82, ' 312,90 302,250 244,318 120,332 -120,334 -242,320 -300,252 -310,90'))],
  potEars: [
    sheet(C.blue, cut('-280,36! -360,26 -426,44 -436,100 -410,142 -350,146 -280,138!'), round(-356, 86, 38, { ry: 20, seed: 2 })),
    sheet(C.blue, cut('280,32! 362,22 428,42 434,98 408,140 350,142 280,134!'), round(356, 86, 38, { ry: 20, seed: 4 }))],
  potShine: [sheet(C.sky, cut('-246,110! -214,116! -206,210 -180,272! -214,262 -240,200'), [], flat)],
  lid: [
    sheet(C.navy, cut('-44,-182 -54,-246 44,-252 42,-182!')),
    sheet(C.blue, cut('-318,-26! -262,-130 -130,-190 0,-204 130,-192 262,-132 318,-26! 306,16 240,46 120,70 0,78 -120,70 -240,46 -306,14')),
    sheet(C.sky, cut('-216,-66! -190,-120 -110,-152! -150,-112 -176,-60!'), [], flat)],
  spoon: [
    sheet(C.toast, cut('-20,-96 -19,-260 -24,-412! 8,-434 26,-410! 20,-260 20,-96 46,-44 58,20 44,90 0,120 -44,90 -58,20 -46,-44'), [round(0, -388, 8, { seed: 2 })]),
    sheet(C.biscuit, cut('-26,-20 0,-56 28,-20 36,30 0,80 -36,30'), [], flat)],
  // Seen from above, with the spoon at the right; laid flat when it's drawn.
  swirl: [sheet(C.butter, spiral(-4, 186, 300, 26, 46)), sheet(C.amber, spiral(168, 214, 190, 110, 34))],
  ripple: [sheet(C.butter, oval(0, 0, 74, 22, 3), oval(0, -1, 56, 14, 4), flat)],
  steam: [sheet(C.steel, strip('0,0 -46,-60 -6,-120 36,-180 -10,-250', 36, { seed: 4, taper: .3, taper0: .5, step: 40, vary: .06 }))],
  drop: [sheet(C.orange, cut('0,-30! 18,0 0,20 -18,0'))],

  board: [
    sheet(C.toast, cut('-420,-214! 404,-224! 424,-196 426,196 408,222! -410,228! -428,200 -430,-190')),
    ...[[-360, -150, 300], [20, 170, 340], [-120, -178, 220]].map(([x, y, length], i) => sheet(C.crust, blade(x, y, length, 8, 1, .01 * i), [], flat))],
  blade: [
    sheet(C.steel, cut('-34,-330! 20,-250 52,-130 56,60 52,138! -36,138! -36,-100')),
    sheet(C.white, cut('18,-250! 50,-130 54,60 50,136! 34,136! 36,60 32,-130'), [], flat)],
  handle: [
    sheet(C.navy, cut('-36,132! 30,132! 34,220 28,330 30,388 -6,406 -40,384 -32,300 -40,220')),
    sheet(C.sky, round(-3, 196, 9, { seed: 2 }), [], flat), sheet(C.sky, round(-3, 310, 9, { seed: 4 }), [], flat)],
  carrot: [
    sheet(C.orange, cut('-240,-96! -200,-104 -60,-92 120,-66 280,-36 372,2! 286,42 120,72 -60,98 -200,106 -240,94!')),
    ...[[-170, -92, 64, 80], [-40, 80, 70, -98], [90, -62, 50, 76], [200, 36, 40, -100], [-110, 20, 60, 80]].map(([x, y, length, turn]) =>
      sheet(C.amber, blade(x, y, length, 11, turn, .05), [], flat))],
  carrotTop: [
    sheet(C.basil, scallop(cut('-230,-30! -300,-90 -400,-120 -424,-60 -360,-10 -240,10!'), 8, 26, { seed: 2 })),
    sheet(C.leaf, scallop(cut('-230,40! -310,10 -410,10 -430,70 -350,110 -232,70!'), 9, 26, { seed: 7 }))],
  coin: [sheet(C.orange, round(0, 0, 100, { seed: 5, wob: .03 })), sheet(C.amber, scallop(round(0, 0, 44, { seed: 3 }), 6, 18, { seed: 4 }))],

  panBack: [sheet(C.slate, oval(-70, 64, 286, 72, 3))],
  panRim: [sheet(C.ink, oval(-70, 60, 306, 86, 2), oval(-70, 62, 278, 68, 3))],
  panFront: [sheet(C.ink, front(-70, 62, 296, 74, ' 222,128 166,184 60,204 -200,206 -306,186 -362,130'))],
  panHandle: [sheet(C.bark, strip('196,96 330,40 452,-16', 54, { seed: 3, vary: .05, step: 140 }), round(424, -4, 11, { seed: 3 }))],
  pepperBit: [sheet(C.tomato, cut('-70,20 -40,-36 30,-50 78,-14! 60,10 20,-14 -24,0 -40,40!'))],
  peaBit: [
    sheet(C.leaf, cut('-84,-6! -30,-38 40,-34 86,2! 36,34 -34,32')),
    sheet(C.lime, round(-26, -2, 16, { seed: 2 })), sheet(C.lime, round(10, 0, 18, { seed: 4 })), sheet(C.lime, round(42, 0, 13, { seed: 3 }))],
  mushroomBit: [
    sheet(C.crust, cut('-24,4! -70,10! -78,-26 -36,-68 32,-70 76,-30 70,8! 26,4! 28,52 0,66 -28,52')),
    sheet(C.cream, cut('-12,-8! -50,-6! -52,-24 -24,-46 22,-48 52,-26 50,-8! 14,-8! 15,42 0,50 -15,42'), [], flat)],
  onionBit: [
    sheet(C.beet, round(0, 0, 58, { seed: 2 }), round(0, 0, 40, { seed: 5 })), sheet(C.pink, round(0, 0, 32, { seed: 6 }), round(0, 0, 16, { seed: 7 }))],
};
