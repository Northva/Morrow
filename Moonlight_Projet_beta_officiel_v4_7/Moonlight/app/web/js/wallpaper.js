// ----- Fonds d'écran : bibliothèque (images importées) + suggestions -----
const WALLS = [
  ['aurora', 'Aurore'], ['nebula', 'Nébuleuse'], ['ocean', 'Océan'], ['forest', 'Forêt'],
  ['sunset', 'Coucher de soleil'], ['midnight', 'Minuit'], ['sakura', 'Sakura'], ['ember', 'Braise']
];
let wallLib = [];
const wallUrl = (id) => '/user/wallpaper/' + id;
function applyWallpaper() {
  const w = $('#wall');
  let mode = cfg.wallpaper || 'none';
  if (mode === 'file') mode = 'none'; // ancien format : converti en image de la bibliothèque par loadWallLib()
  const veil = (cfg.wallveil == null ? 45 : cfg.wallveil) / 100;
  document.documentElement.style.setProperty('--veil', veil);
  w.style.backgroundImage = '';
  w.removeAttribute('data-preset');
  if (mode.startsWith('lib:')) w.style.backgroundImage = `url(${wallUrl(mode.slice(4))})`;
  else if (mode.startsWith('preset:')) w.dataset.preset = mode.slice(7);
  document.body.classList.toggle('has-wall', mode !== 'none');
  $('#wallveil').value = Math.round(veil * 100);
  $('#wallrm').style.display = mode === 'none' ? 'none' : '';
  document.querySelectorAll('#wallpresets .wp').forEach(b => b.classList.toggle('on', mode === 'preset:' + b.dataset.p));
  document.querySelectorAll('#wallmine .wp').forEach(b => b.classList.toggle('on', mode === 'lib:' + b.dataset.id));
}
function renderWallLib() {
  const box = $('#wallmine'); box.textContent = '';
  $('#wallempty').style.display = wallLib.length ? 'none' : '';
  wallLib.forEach(it => {
    const wrap = document.createElement('div'); wrap.className = 'wpw';
    const b = document.createElement('button');
    b.className = 'wp'; b.dataset.id = it.id; b.title = it.name; b.setAttribute('aria-label', 'Fond d\'écran ' + it.name);
    const i = document.createElement('i');
    i.style.backgroundImage = `url(${wallUrl(it.id)})`; i.style.backgroundSize = 'cover'; i.style.backgroundPosition = 'center';
    const s = document.createElement('span'); s.textContent = it.name;
    b.append(i, s);
    b.onclick = () => { cfg.wallpaper = 'lib:' + it.id; remember({ wallpaper: cfg.wallpaper }); applyWallpaper(); };
    const x = document.createElement('button');
    x.className = 'wpx'; x.textContent = '×'; x.title = 'Supprimer de la bibliothèque'; x.setAttribute('aria-label', 'Supprimer ' + it.name);
    x.onclick = async (ev) => {
      ev.stopPropagation();
      if (!confirm('Supprimer « ' + it.name + ' » de la bibliothèque ?')) return;
      try { await moonlight.removeWallpaper(it.id); } catch (e) { toast(e.message || 'Suppression impossible.'); return; }
      wallLib = wallLib.filter(z => z.id !== it.id);
      if (cfg.wallpaper === 'lib:' + it.id) cfg.wallpaper = 'none';
      renderWallLib(); applyWallpaper(); toast('Image supprimée');
    };
    wrap.append(b, x); box.appendChild(wrap);
  });
}
async function loadWallLib() {
  try {
    const r = await moonlight.wallpapers();
    wallLib = r.items || [];
    if (r.wallpaper) cfg.wallpaper = r.wallpaper;
  } catch (e) { wallLib = []; }
  renderWallLib(); applyWallpaper();
}
const wp = $('#wallpresets');
WALLS.forEach(([id, label]) => {
  const b = document.createElement('button');
  b.className = 'wp'; b.dataset.p = id; b.title = label; b.setAttribute('aria-label', 'Fond d\'écran ' + label);
  b.innerHTML = `<i data-preset="${id}"></i><span>${label}</span>`;
  b.onclick = () => { cfg.wallpaper = 'preset:' + id; remember({ wallpaper: cfg.wallpaper }); applyWallpaper(); };
  wp.appendChild(b);
});
// Le bouton « Importer » est un <label for="wallfile"> : le sélecteur de fichiers s'ouvre sans passer par du JavaScript
$('#wallimport').onkeydown = (e) => { if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); $('#wallfile').click(); } };
$('#wallfile').onchange = async (e) => {
  const files = Array.from(e.target.files || []); e.target.value = '';
  if (!files.length) return;
  let done = 0;
  for (const f of files) {
    if (f.size > 20 * 1024 * 1024) { toast('« ' + f.name + ' » est trop lourde (20 Mo maximum).'); continue; }
    try {
      const r = await moonlight.setWallpaper(f);
      wallLib.push({ id: r.id, name: r.name }); cfg.wallpaper = 'lib:' + r.id; done++;
    } catch (err) { toast(err && err.message ? err.message : 'Import impossible.'); }
  }
  if (done) { renderWallLib(); applyWallpaper(); toast(done > 1 ? done + ' images importées' : 'Fond d\'écran importé'); }
};
$('#wallrm').onclick = async () => {
  try { await moonlight.removeWallpaper(); } catch (e) {}
  cfg.wallpaper = 'none'; applyWallpaper(); toast('Fond d\'écran retiré (ta bibliothèque est conservée)');
};
let wvT;
$('#wallveil').oninput = () => {
  cfg.wallveil = +$('#wallveil').value;
  document.documentElement.style.setProperty('--veil', cfg.wallveil / 100);
  clearTimeout(wvT); wvT = setTimeout(() => remember({ wallveil: cfg.wallveil }), 400);
};
