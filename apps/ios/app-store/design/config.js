// The iPhone set. One frame is 1320 x 2868. Render with: node render.mjs iphone
window.CONFIG = {
  logos: ['youtube', 'instagram', 'tiktok', 'facebook', 'pinterest', 'web'],
  screens: Object.fromEntries(['recipe', 'save', 'library', 'cook', 'plan', 'groceries', 'smartplan', 'feeds', 'discover'].map(s => [s, `screens/iphone/${s}.jpg`])),
  // Pieces cut out of a screen and enlarged: file, then x, y, w, h and corner radius in screenshot pixels.
  crops: {
    timer: ['screens/iphone/timer.jpg', 60, 2381, 555, 108, 54],
    taco: ['screens/iphone/plan.jpg', 48, 904, 1110, 138, 60],
    ai: ['screens/iphone/smartplan.jpg', 48, 454, 1110, 150, 75],
  },

  colors: { tomato: '#E23D28', basil: '#14714A', blueberry: '#3448B8', lemon: '#FFC42E', cream: '#FFF6E6', ink: '#33190B' },
  frames: [
    { bg: 'tomato', title: ['Every', 'recipe'], ink: 'cream', size: 400, sub: 'Saved, synced and cooked\nfrom one place.',
      screen: 'recipe', phone: { x: 6, y: 1236, w: 1130, rot: -7 } },
    { bg: 'basil', title: ['Save from', 'anywhere'], ink: 'cream', size: 300, sub: 'Videos, posts and any website.', logos: true,
      screen: 'save', phone: { x: 140, y: 1330, w: 1040, rot: 0, status: false } },
    { bg: 'blueberry', title: ['Sync with', 'Mealie'], ink: 'cream', size: 300, sub: 'Your own server, synced both ways.',
      screen: 'library', phone: { x: 105, y: 1290, w: 1110, rot: 0 },
      pair: { y: 860, size: 330, left: ['logos/mealie.png', '#fff', .74], right: ['icons/n-pot.png', '#FFC42E', 1] } },
    { bg: 'lemon', title: ['Cook step', 'by step'], ink: 'ink', size: 300, sub: 'Tap a time to start its timer.',
      screen: 'cook', phone: { x: 130, y: 880, w: 1060, rot: 0 }, callouts: [{ crop: 'timer', x: 60, y: 2500, w: 1200 }] },
    { bg: 'tomato', title: ['Plan', 'your week'], ink: 'cream', size: 300, sub: 'Add recipes, or just an idea.',
      screen: 'plan', phone: { x: 130, y: 880, w: 1060, rot: 0 }, callouts: [{ crop: 'taco', x: 50, y: 1652, w: 1220 }] },
    { bg: 'basil', title: ['Shop from', 'one list'], ink: 'cream', size: 300, sub: 'It stays in sync with Reminders.',
      screen: 'groceries', phone: { x: 130, y: 880, w: 1060, rot: 0 } },
    { bg: 'blueberry', title: ['Fill the', 'gaps'], ink: 'cream', size: 300, sub: 'Apple Intelligence plans your empty days.',
      screen: 'smartplan', phone: { x: 130, y: 880, w: 1060, rot: 0 }, callouts: [{ crop: 'ai', x: 60, y: 1265, w: 1200 }] },
    { bg: 'lemon', title: ['Follow', 'great cooks'], ink: 'ink', size: 300, sub: 'Sites, YouTube channels and Reddit.',
      screen: 'feeds', phone: { x: 130, y: 880, w: 1060, rot: 0 } },
    { bg: 'tomato', title: ['Borrow from', 'a friend'], ink: 'cream', size: 300, sub: 'Browse a shared Mealie server.',
      screen: 'discover', phone: { x: 130, y: 880, w: 1060, rot: 0 } },
    { bg: 'blueberry', title: ['Just', 'recipes'], ink: 'cream', size: 300, sub: 'Open source. No account. No ads.\nPick the icon you like.', closing: true },
  ],
};
