// Outils et état partagés par tous les écrans
const $ = (s) => document.querySelector(s);
let insts = [], cur = null, ptype = 'modpack', provider = 'modrinth', cat = '', res = '';
const vmap = {};   // version -> type (release, snapshot...)
const color = (s) => `hsl(${[...s].reduce((a, c) => a * 31 + c.charCodeAt(0), 7) % 360} 70% 72%)`;

// Petit message qui apparaît en bas de la fenêtre
let tt;
function toast(t) { const e = $('#toast'); e.textContent = t; e.classList.add('show'); clearTimeout(tt); tt = setTimeout(() => e.classList.remove('show'), 3500); }

// Mémoire de l'application : réglages gardés dans %APPDATA%\.moonlight\settings.json
let cfg = {};
function remember(o) { Object.assign(cfg, o); moonlight.saveSettings(o).catch(() => {}); }
