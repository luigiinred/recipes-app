// The iPad, Mac and iPhone Duo sets, from screens/<device>/<scene>.jpg. Render with: node render.mjs <device>
const PAGES = {
  every: { bg: 'tomato', title: ['Every', 'recipe'], sub: 'Saved, synced and cooked from one place.', screen: 'recipe' },
  save: { bg: 'basil', title: ['Save from', 'anywhere'], sub: 'Videos, posts and any website.', screen: 'save', logos: true },
  mealie: { bg: 'blueberry', title: ['Sync with', 'Mealie'], sub: 'Your own server, synced both ways.', screen: 'library', pair: true },
  cook: { bg: 'lemon', title: ['Cook step', 'by step'], sub: 'Tap a time to start its timer.', screen: 'cook' },
  plan: { bg: 'tomato', title: ['Plan', 'your week'], sub: 'Add recipes, or just an idea.', screen: 'plan' },
  shop: { bg: 'basil', title: ['Shop from', 'one list'], sub: 'It stays in sync with Reminders.', screen: 'groceries' },
  smart: { bg: 'blueberry', title: ['Fill the', 'gaps'], sub: 'Apple Intelligence plans your empty days.', screen: 'smartplan' },
  follow: { bg: 'lemon', title: ['Follow', 'great cooks'], sub: 'Sites, YouTube channels and Reddit.', screen: 'feeds' },
  friend: { bg: 'tomato', title: ['Borrow from', 'a friend'], sub: 'Browse a shared Mealie server.', screen: 'discover' },
  closing: { bg: 'blueberry', title: ['Just', 'recipes'], sub: 'Open source. No account. No ads. Pick the icon you like.', closing: true },
};
const ALL = ['every', 'save', 'mealie', 'cook', 'plan', 'shop', 'smart', 'follow', 'friend', 'closing'];
// w, h: Apple's size. dev: device width, top and corner radius. s: food scale. ys: heights of the foods at each seam.
window.DEVICES = {
  ipad: { w: 2752, h: 2064, pages: ALL, dev: { w: 2280, y: 640, r: 74, bezel: 34 }, s: 1.0, ys: [1180, 1840], pad: 236, title: 300, sub: 74 },
  mac: { w: 2880, h: 1800, pages: ALL.filter(p => p !== 'friend'), override: { every: { screen: 'home' }, cook: { sub: 'Click a time to start its timer.' } }, dev: { w: 2360, y: 590, r: 34, bezel: 0 }, s: .95, ys: [1030, 1610], pad: 260, title: 280, sub: 70 },
  'iphone-duo-open': { w: 2853, h: 2007, pages: ALL, dev: { w: 2200, y: 620, r: 110, bezel: 30 }, s: 1.0, ys: [1150, 1790], pad: 326, title: 300, sub: 74 },
  'iphone-duo': { w: 1398, h: 2034, pages: ALL, stack: true, dev: { w: 1060, y: 730, r: 104, bezel: 26 }, s: .78, ys: [1180, 1840], pad: 84, title: 262, sub: 54 },
};
