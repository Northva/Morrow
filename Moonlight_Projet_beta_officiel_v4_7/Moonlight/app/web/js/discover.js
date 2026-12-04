// Catégories et résolutions proposées dans l'onglet Découvrir
const CATS = {
  mod: {"Optimisation":"optimization","Technologie":"technology","Magie":"magic","Aventure":"adventure","Équipement":"equipment","Décoration":"decoration","Stockage":"storage","Utilitaire":"utility","Bibliothèque":"library","Monstres":"mobs","Monde":"worldgen","Social":"social"},
  modpack: {"Aventure":"adventure","Combat":"combat","Technologie":"technology","Magie":"magic","Quêtes":"quests","Multijoueur":"multiplayer","Optimisation":"optimization","Léger":"lightweight","Défi":"challenging"},
  resourcepack: {"Photo Realistic":"realistic","Traditional":"vanilla-like","Modern":"simplistic","Medieval":"themed","Steampunk":"themed","Font Packs":"fonts","Mod Support":"modded","Miscellaneous":"tweaks"}
};
const RES = {"16x":"16x","32x":"32x","64x":"64x","128x":"128x","256x":"256x","512x et plus":"512x+"};

// ----- Découvrir -----
function chips(el, map, set) {
  el.innerHTML = '';
  Object.keys(map).forEach(label => {
    const c = document.createElement('button'); c.className = 'chip'; c.textContent = label;
    c.onclick = () => {
      const was = c.classList.contains('on');
      el.querySelectorAll('.chip').forEach(x => x.classList.remove('on'));
      if (!was) c.classList.add('on'); set(was ? '' : map[label]);
    };
    el.appendChild(c);
  });
}
function setType(t) {
  ptype = t; cat = ''; res = '';
  chips($('#cats'), CATS[t], v => cat = v);
  chips($('#res'), RES, v => res = v);
  $('#res-block').style.display = t === 'resourcepack' ? 'block' : 'none';
  $('#ld').style.display = (t === 'modpack' || t === 'mod') ? 'inline-block' : 'none';
  $('#results').innerHTML = '';
}
document.querySelectorAll('.tab[data-t]').forEach(t => t.onclick = () => {
  document.querySelectorAll('.tab[data-t]').forEach(x => x.classList.remove('on')); t.classList.add('on'); setType(t.dataset.t);
});
document.querySelectorAll('.tab[data-p]').forEach(t => t.onclick = () => {
  document.querySelectorAll('.tab[data-p]').forEach(x => x.classList.remove('on')); t.classList.add('on'); provider = t.dataset.p; $('#results').innerHTML = '';
});

async function search() {
  $('#pmsg').textContent = ''; $('#results').innerHTML = '<div class="card sk"><div class="ic"></div><div style="flex:1"><i style="width:60%"></i><i></i><i style="width:40%"></i></div></div>'.repeat(6);
  try {
    const items = await moonlight.search({ provider, type: ptype, query: $('#q').value, category: cat, resolution: res, loader: (ptype === 'modpack' || ptype === 'mod') ? $('#ld').value : '', version: $('#pv').value });
    $('#results').innerHTML = ''; $('#pmsg').textContent = items.length ? '' : 'Aucun résultat. Essaie avec moins de filtres.';
    items.forEach(it => {
      const d = document.createElement('div'); d.className = 'card';
      const img = document.createElement('img'); if (it.icon) img.src = it.icon; img.alt = '';
      const box = document.createElement('div');
      const h = document.createElement('h3'); h.textContent = `${it.title} · ${it.author || ''}`;
      const p = document.createElement('p'); p.textContent = it.desc || '';
      const b = document.createElement('button'); b.className = 'go';
      b.textContent = ptype === 'modpack' ? 'Créer l’instance' : 'Installer';
      const target = insts.find(x => x.id === cur);
      b.onclick = async () => {
        b.disabled = true; b.textContent = 'Installation…';
        try {
          await moonlight.install({ provider, type: ptype, id: it.id, title: it.title, version: $('#pv').value || (ptype === 'mod' && target ? target.version : ''), loader: $('#ld').value || (ptype === 'mod' && target && target.loader !== 'vanilla' ? target.loader : ''), instanceId: cur });
          b.textContent = 'Installé'; if (ptype === 'modpack') await loadInst();
        } catch (e) { b.textContent = 'Échec'; $('#pmsg').textContent = e.message; b.disabled = false; }
      };
      box.append(h, p, b); d.append(img, box); $('#results').appendChild(d);
    });
  } catch (e) { $('#results').innerHTML = ''; $('#pmsg').textContent = e.message; }
}
$('#search').onclick = search;
$('#q').onkeydown = e => { if (e.key === 'Enter') search(); };
