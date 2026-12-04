// ----- Démarrage -----
function fillVersions(list) {
  list.forEach(v => vmap[v.id] = v.type);
  const groups = [['release', 'Versions officielles'], ['snapshot', 'Snapshots'], ['old_beta', 'Anciennes bêtas'], ['old_alpha', 'Anciennes alphas']];
  ['#ver', '#pv', '#dv'].forEach(sel => {
    const el = $(sel);
    el.querySelectorAll('optgroup').forEach(g => g.remove());
    groups.forEach(([t, label]) => {
      const og = document.createElement('optgroup'); og.label = label;
      list.filter(v => v.type === t).forEach(v => og.appendChild(new Option(v.id, v.id)));
      if (og.children.length) el.appendChild(og);
    });
  });
  const latest = list.find(v => v.type === 'release').id;
  $('#dv').value = latest;
  $('#ver').value = (cfg.version && vmap[cfg.version]) ? cfg.version : latest;
}
function loadVersions(essai) {
  moonlight.versions().then(fillVersions).catch(() => {
    if (essai < 6) setTimeout(() => loadVersions(essai + 1), 4000);
    else toast('Impossible de charger les versions de Minecraft. Vérifie ta connexion Internet.');
  });
}
(async () => {
  try { cfg = await moonlight.getSettings(); } catch (e) { cfg = {}; }
  if (cfg.theme) applyTheme(cfg.theme);
  try { if (window.applyWallpaper) applyWallpaper(); if (window.loadWallLib) loadWallLib(); } catch (e) { console.error(e); }
  try { if (window.fillUpdateField) fillUpdateField(); } catch (e) { console.error(e); }
  if (cfg.ram) $('#ram').value = cfg.ram;
  if (cfg.hasKey) $('#cfkey').placeholder = 'Clé enregistrée (colle-en une autre pour la remplacer)';
  if (!cfg.welcomed && !localStorage.getItem('moonlight-welcome')) $('#welcome').style.display = 'flex';
  else if (!cfg.welcomed) remember({ welcomed: true });
  setType('modpack');
  loadVersions(0);
  try { await loadInst(); } catch (e) { toast('Impossible de lire tes instances : ' + e.message); }
  if (cfg.instance && insts.some(i => i.id === cfg.instance)) { cur = cfg.instance; refreshPlay(); show('play'); }
})();
$('#start').onclick = () => { remember({ welcomed: true }); localStorage.setItem('moonlight-welcome', '1'); $('#welcome').classList.add('out'); setTimeout(() => $('#welcome').style.display = 'none', 350); };
