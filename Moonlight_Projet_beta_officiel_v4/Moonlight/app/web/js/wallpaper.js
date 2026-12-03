// ----- Fonds d'écran : importer le sien ou choisir une suggestion -----
const WALLS = [
  ['aurora', 'Aurore'], ['nebula', 'Nébuleuse'], ['ocean', 'Océan'], ['forest', 'Forêt'],
  ['sunset', 'Coucher de soleil'], ['midnight', 'Minuit'], ['sakura', 'Sakura'], ['ember', 'Braise']
];
function applyWallpaper() {
  const w = $('#wall'), mode = cfg.wallpaper || 'none';
  const veil = (cfg.wallveil == null ? 45 : cfg.wallveil) / 100;
  document.documentElement.style.setProperty('--veil', veil);
  w.style.backgroundImage = '';
  w.removeAttribute('data-preset');
  if (mode === 'file') w.style.backgroundImage = `url(/user/wallpaper?v=${cfg.wallv || Date.now()})`;
  else if (mode.startsWith('preset:')) w.dataset.preset = mode.slice(7);
  document.body.classList.toggle('has-wall', mode !== 'none');
  $('#wallveil').value = Math.round(veil * 100);
  $('#wallrm').style.display = mode === 'none' ? 'none' : '';
  document.querySelectorAll('#wallpresets .wp').forEach(b => b.classList.toggle('on', mode === 'preset:' + b.dataset.p));
}
const wp = $('#wallpresets');
WALLS.forEach(([id, label]) => {
  const b = document.createElement('button');
  b.className = 'wp'; b.dataset.p = id; b.title = label; b.setAttribute('aria-label', 'Fond d\'écran ' + label);
  b.innerHTML = `<i data-preset="${id}"></i><span>${label}</span>`;
  b.onclick = () => { cfg.wallpaper = 'preset:' + id; remember({ wallpaper: cfg.wallpaper }); applyWallpaper(); };
  wp.appendChild(b);
});
$('#wallimport').onclick = () => $('#wallfile').click();
$('#wallfile').onchange = async (e) => {
  const f = e.target.files[0]; e.target.value = '';
  if (!f) return;
  if (f.size > 20 * 1024 * 1024) { toast('Image trop lourde (20 Mo maximum).'); return; }
  try {
    const r = await moonlight.setWallpaper(f);
    cfg.wallpaper = 'file'; cfg.wallv = r.v; applyWallpaper(); toast('Fond d\'écran importé');
  } catch (err) { toast(err.message); }
};
$('#wallrm').onclick = async () => {
  try { await moonlight.removeWallpaper(); } catch (e) {}
  cfg.wallpaper = 'none'; applyWallpaper(); toast('Fond d\'écran retiré');
};
let wvT;
$('#wallveil').oninput = () => {
  cfg.wallveil = +$('#wallveil').value;
  document.documentElement.style.setProperty('--veil', cfg.wallveil / 100);
  clearTimeout(wvT); wvT = setTimeout(() => remember({ wallveil: cfg.wallveil }), 400);
};
