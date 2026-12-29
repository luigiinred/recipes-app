// node build.mjs   Writes index.html. HyperFrames reads clips from the page source, so nothing is added at runtime.
import { readFileSync, writeFileSync } from 'node:fs';
import vm from 'node:vm';

const { F, lemon, tomato, leaf, berry } = vm.runInNewContext(`${readFileSync(new URL('assets/shapes.js', import.meta.url), 'utf8')};({ F, lemon, tomato, leaf, berry })`);
// 100 bpm: a bar is 2.4 s, so every scene change lands on the music.
const W = 886, BG = { tomato: '#E23D28', basil: '#14714A', blueberry: '#3448B8', lemon: '#FFC42E' };
const SCENES = [
  { at: 0, bg: 'tomato', title: 'Every\nrecipe', size: 262, sub: 'Saved, synced and cooked\nfrom one place.', y: 740, clip: 'hero' },
  { at: 3.6, bg: 'basil', title: 'Save from\nanywhere', size: 161, sub: 'Videos, posts and any website.', y: 760, still: 'save' },
  { at: 7.2, bg: 'blueberry', title: 'Sync with\nMealie', size: 161, sub: 'Your own server, synced both ways.', y: 780, still: 'library' },
  { at: 9.6, bg: 'lemon', title: 'Cook step\nby step', size: 161, sub: 'Tap a time to start its timer.', y: 496, clip: 'cook' },
  { at: 14.4, bg: 'tomato', title: 'Plan\nyour week', size: 161, sub: 'Add recipes, or just an idea.', y: 496, clip: 'plan' },
  { at: 18, bg: 'basil', title: 'Shop from\none list', size: 161, sub: 'It stays in sync with Reminders.', y: 496, clip: 'shop' },
  { at: 21.6, bg: 'blueberry', title: 'Just\nrecipes', size: 230, sub: 'Open source. No account. No ads.\nPick the icon you like.' },
];
const END = 26.4, strip = [];
const add = html => { strip.push(html); };

SCENES.forEach((s, i) => {
  s.subY = Math.round(84 + s.size * .87 * 2 + 40);
  add(`<div class="panel ${s.bg}" style="left:${i * W}px;background:${BG[s.bg]}"><h1 style="font-size:${s.size}px">${s.title}</h1><p style="top:${s.subY}px">${s.sub}</p></div>`);
});
// Two foods sit on each seam between panels, behind the phones.
const foods = [
  [lemon(0, 1140, 330, 100), F('strawberry', 0, 1690, .56, 14)],
  [tomato(0, 1080, 310, { rot: 12 }), F('garlic', 0, 1700, .62, 14)],
  [leaf(6, 1140, 400, -122) + leaf(0, 1152, 385, -42) + leaf(0, 1132, 360, -166, '#1F8451'), F('chili', 0, 1660, .62, 24)],
  [berry(-10, 900, 76, 10) + berry(38, 1020, 94, 70, 8) + berry(-24, 1140, 60, 30, 11), F('peas', 0, 1640, .62, -58)],
  [F('mushroom', 0, 1010, .76, 16), F('radish', 0, 1700, .56, -24)],
  [F('carrot', 0, 1010, .74, 24), F('kiwi', 0, 1680, .55)],
];
foods.forEach((pair, i) => pair.forEach((art, k) => add(`<svg class="food" id="f${i}${k}" style="left:${(i + 1) * W}px" viewBox="0 0 886 1920">${art}</svg>`)));
[F('cheese', 850, 770, .62, 12), F('corn', 850, 1290, .6, 28), F('bread', 690, 1850, .6, 14)].forEach((art, k) => add(`<svg class="food" id="e${k}" style="left:${6 * W}px" viewBox="0 0 886 1920">${art}</svg>`));

SCENES.forEach((s, i) => {
  if (!s.y) return;
  const next = SCENES[i + 1].at, from = Math.max(0, s.at - .5), len = (next + .5 - from).toFixed(2);
  const media = s.clip ? `<video id="v-${s.clip}" class="clip" src="assets/${s.clip}.mp4" muted playsinline data-start="${from}" data-duration="${len}" data-track-index="${i % 2}"></video>`
    : s.still === 'library' ? '<img src="assets/library.jpg"><img src="assets/status.png" style="height:auto">'
    : '<img src="assets/caprese.jpg" style="height:900px"><div class="page"><b>Caprese Salad</b><i style="width:560px"></i><i style="width:590px"></i><i style="width:430px"></i><b style="font-size:38px;margin-top:44px">Ingredients</b><i style="width:380px"></i><i style="width:470px"></i></div><div id="dim" style="position:absolute;inset:0;background:rgba(0,0,0,.28)"></div><div class="sheet" id="sheet"><img src="assets/share.jpg"><div class="grab"></div></div><div style="position:absolute;left:214px;top:24px;width:248px;height:62px;border-radius:31px;background:#000"></div>';
  add(`<div class="phone" id="ph${i}" style="left:${i * W + 87}px;top:${s.y}px"><div class="screen">${media}${s.clip === 'cook' ? '<div id="tap"></div>' : ''}</div></div>`);
});

const tile = (id, src, x, y, z, k, bg = '#fff') => add(`<div class="tile" id="${id}" style="left:${x}px;top:${y}px;width:${z}px;height:${z}px;border-radius:${z * .225}px;background:${bg}"><img src="assets/${src}" style="width:${z * k}px;height:${z * k}px;object-fit:contain"></div>`);
['youtube', 'instagram', 'tiktok', 'facebook', 'pinterest'].forEach((l, i) => tile(`l${i}`, `logos/${l}.png`, W + 56 + i * 131, SCENES[1].subY + 84, 112, l === 'youtube' ? .82 : .66));
add(`<div class="tile" id="l5" style="left:${W + 56 + 5 * 131}px;top:${SCENES[1].subY + 84}px;width:112px;height:112px;border-radius:25px"><svg width="74" height="74" viewBox="0 0 100 100" fill="none" stroke="#2b2320" stroke-width="6"><circle cx="50" cy="50" r="42"/><ellipse cx="50" cy="50" rx="19" ry="42"/><path d="M8 50h84M15 28h70M15 72h70"/></svg></div>`);
const my = SCENES[2].subY + 82;
tile('m0', 'logos/mealie.png', 2 * W + 138, my, 220, .74); tile('m1', 'icons/n-pot.png', 2 * W + 528, my, 220, 1);
['M0 0H124M94 -30L124 0L94 30', 'M124 0H0M30 -30L0 0L30 30'].forEach((d, i) => add(`<svg id="a${i}" style="position:absolute;left:${2 * W + 381}px;top:${my + 30 + i * 80}px;overflow:visible" width="124" height="80" fill="none" stroke="#FFF6E6" stroke-width="18" stroke-linecap="round" stroke-linejoin="round"><path transform="translate(0 40)" d="${d}"/></svg>`));
tile('pot', 'icons/n-pot.png', 6 * W + 202, 690, 482, 1);
['l-pan-edge', 't-shakshuka', 'u-pizza', 'v-ramen', 'x-pancakes', 'y-cherry-pie', 'z-salad', 'a-tomato-slice'].forEach((id, i) => tile(`i${i}`, `icons/${id}.png`, 6 * W + 70 + (i % 4) * 193, 1340 + Math.floor(i / 4) * 201, 166, 1));


const moves = `const W = ${W}, PAN = .8, END = ${END}, SCENES = ${JSON.stringify(SCENES.map(s => ({ at: s.at, phone: !!s.y })))};
const tl = gsap.timeline({ paused: true }), back = 'back.out(1.7)';
SCENES.forEach((s, i) => {
  if (i) tl.to('#strip', { x: -i * W, duration: PAN, ease: 'power3.inOut' }, s.at - PAN / 2);
  if (i && s.phone) tl.fromTo(\`#ph\${i}\`, { y: 260 }, { y: 0, duration: 1, ease: 'power3.out' }, s.at - .3);
});
// Everything starts settled in frame 0, so the poster frame is complete.
for (let i = 0; i < 6; i++) for (let k = 0; k < 2; k++) {
  const t = i ? SCENES[i].at - .5 : .4, y = [1100, 1680][k];
  tl.fromTo(\`#f\${i}\${k}\`, { rotation: k ? -7 : 7, transformOrigin: \`0px \${y}px\` }, { rotation: k ? 7 : -7, duration: SCENES[i + 1].at - t, ease: 'sine.inOut' }, t)
    .to(\`#f\${i}\${k}\`, { rotation: k ? -5 : 5, duration: 2.4, ease: 'sine.inOut' }, SCENES[i + 1].at);
}
[0, 1, 2, 3, 4, 5].forEach(i => tl.fromTo(\`#l\${i}\`, { scale: 0, rotation: -30 }, { scale: 1, rotation: 0, duration: .5, ease: back }, 3.75 + i * .15));
tl.fromTo('#dim', { opacity: 0 }, { opacity: 1, duration: .5 }, 4.8).fromTo('#sheet', { y: 1100 }, { y: 0, duration: .75, ease: 'power3.out' }, 4.8);
tl.fromTo('#m0', { scale: 0, rotation: -40 }, { scale: 1, rotation: 0, duration: .6, ease: back }, 7.1).fromTo('#m1', { scale: 0, rotation: 40 }, { scale: 1, rotation: 0, duration: .6, ease: back }, 7.1);
tl.fromTo('#a0', { scaleX: 0, transformOrigin: '0% 50%' }, { scaleX: 1, duration: .4, ease: 'power2.out' }, 7.8).fromTo('#a1', { scaleX: 0, transformOrigin: '100% 50%' }, { scaleX: 1, duration: .4, ease: 'power2.out' }, 8.1);
tl.to('#a0', { x: 14, duration: .3, yoyo: true, repeat: 1 }, 8.6).to('#a1', { x: -14, duration: .3, yoyo: true, repeat: 1 }, 8.6);
tl.fromTo('#tap', { opacity: 0, scale: 1.5 }, { opacity: 1, scale: 1, duration: .25, ease: 'power2.out' }, 12.15).to('#tap', { opacity: 0, scale: 1.7, duration: .35, ease: 'power1.out' }, 12.45);
tl.fromTo('#pot', { scale: 0, rotation: -20 }, { scale: 1, rotation: 0, duration: .8, ease: back }, 21.6);
[0, 1, 2, 3, 4, 5, 6, 7].forEach(i => tl.fromTo(\`#i\${i}\`, { scale: 0, rotation: 25 }, { scale: 1, rotation: 0, duration: .5, ease: back }, 22.2 + i * .15));
[0, 1, 2].forEach(k => tl.fromTo(\`#e\${k}\`, { rotation: 8, transformOrigin: ['850px 770px', '850px 1290px', '690px 1850px'][k] }, { rotation: -6, duration: 4.4, ease: 'sine.inOut' }, 21.8));
tl.to('#pot', { rotation: 4, duration: .3, yoyo: true, repeat: 3, ease: 'sine.inOut' }, 24);
tl.set({}, {}, END);
window.__timelines = window.__timelines || {}; window.__timelines.root = tl;`;

writeFileSync(new URL('index.html', import.meta.url), `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=886, height=1920">
<title>Recipes app preview</title>
<script src="https://cdn.jsdelivr.net/npm/gsap@3.12.5/dist/gsap.min.js"></script>
<style>
@font-face{font-family:Bricolage;src:url(assets/BricolageGrotesque-800.ttf);font-weight:800}
@font-face{font-family:Figtree;src:url(assets/Figtree-600.ttf);font-weight:600}
*{margin:0;box-sizing:border-box}
html,body{width:886px;height:1920px;overflow:hidden;background:#E23D28}
#root{position:relative;width:886px;height:1920px;overflow:hidden}
#strip{position:absolute;left:0;top:0;width:6202px;height:1920px}
.panel{position:absolute;top:0;width:888px;height:1920px}
.panel h1{position:absolute;left:54px;top:84px;font:800 200px/.87 Bricolage;letter-spacing:-.045em;color:#FFF6E6;white-space:pre}
.panel p{position:absolute;left:58px;font:600 43px/1.2 Figtree;letter-spacing:-.01em;color:#FFF6E6;white-space:pre}
.lemon h1,.lemon p{color:#33190B}
.phone{position:absolute;left:87px;width:712px;height:1514px;padding:18px;border-radius:112px;background:#0c0b0b;box-shadow:0 0 0 4px #3a3634,0 0 0 7px #77706b,0 34px 76px rgba(20,5,0,.34)}
.screen{position:relative;width:676px;height:1470px;border-radius:95px;overflow:hidden;background:#fff}
.screen video,.screen>img{position:absolute;left:0;top:0;width:676px;height:1470px;object-fit:cover}
.food{position:absolute;left:0;top:0;width:886px;height:1920px;overflow:visible}
.tile{position:absolute;overflow:hidden;display:grid;place-items:center;background:#fff;box-shadow:0 14px 36px rgba(10,10,40,.3)}
.sheet{position:absolute;left:0;top:380px;width:676px;height:1110px;border-radius:64px 64px 0 0;overflow:hidden;background:#FDF7EC}
.sheet img{width:676px;display:block}
.page{position:absolute;left:40px;top:940px}.page b{display:block;font:800 60px/1 Bricolage;letter-spacing:-.03em;color:#2b2320;margin-bottom:34px}.page i{display:block;height:18px;border-radius:9px;background:#e6e0d8;margin-bottom:20px}
#tap{position:absolute;left:142px;top:398px;width:80px;height:80px;border-radius:50%;background:rgba(51,25,11,.35)}
.grab{position:absolute;left:308px;top:14px;width:60px;height:8px;border-radius:4px;background:#c9c9cd}
</style>
</head>
<body>
<div id="root" data-composition-id="root" data-start="0" data-duration="${END}" data-width="886" data-height="1920">
<div id="strip">
${strip.join('\n')}
</div>
<audio id="music" src="assets/music.wav" data-start="0" data-duration="${END}" data-track-index="9" data-volume="1"></audio>
</div>
<script>
${moves}
</script>
</body>
</html>
`);
