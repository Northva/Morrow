// ----- Modifier une instance : nom, version, loader, mods -----
const edlg = $('#edlg'); let editId = null;
const fmtSize = n => n > 1048576 ? (n / 1048576).toFixed(1) + ' Mo' : Math.max(1, Math.round(n / 1024)) + ' Ko';

function openEdit(id) {
  const i = insts.find(x => x.id === id); if (!i) return;
  editId = id; $('#en').value = i.name;
  const ev = $('#ev'); ev.innerHTML = $('#dv').innerHTML;       // même liste de versions que « Nouvelle instance »
  if (![...ev.options].some(o => o.value === i.version)) ev.appendChild(new Option(i.version, i.version));
  ev.value = i.version; $('#el').value = i.loader;
  edlg.showModal(); renderMods();
}
// Liste des mods d'une instance dans le conteneur `box` (fenêtre Modifier ET écran de l'instance)
async function renderModList(box, id, onChange, countEl) {
  box.innerHTML = '<div class="modempty">Chargement…</div>';
  try {
    const mods = await moonlight.listMods(id);
    if (id !== (box.dataset.id || id)) return;
    box.innerHTML = '';
    if (countEl) countEl.textContent = mods.length ? `(${mods.filter(m => m.enabled).length}/${mods.length} actifs)` : '';
    if (!mods.length) { box.innerHTML = '<div class="modempty">Aucun mod dans cette instance. Ajoute-en avec les boutons ci-dessous.</div>'; return; }
    mods.forEach(m => {
      const r = document.createElement('div'); r.className = 'modrow' + (m.enabled ? '' : ' off');
      const n = document.createElement('span'); n.className = 'mn'; n.textContent = m.name.replace(/\.disabled$/i, ''); n.title = m.name;
      const s = document.createElement('span'); s.className = 'ms'; s.textContent = fmtSize(m.size);
      const t = document.createElement('button'); t.className = 'go sec'; t.textContent = m.enabled ? 'Désactiver' : 'Activer';
      t.onclick = async () => { try { await moonlight.toggleMod(id, m.name); onChange(); } catch (e) { toast(e.message); } };
      const d = document.createElement('button'); d.className = 'go sec'; d.textContent = 'Supprimer';
      d.onclick = async () => { if (!confirm(`Supprimer le mod « ${n.textContent} » ?`)) return; try { await moonlight.deleteMod(id, m.name); onChange(); } catch (e) { toast(e.message); } };
      r.append(n, s, t, d); box.appendChild(r);
    });
  } catch (e) { box.innerHTML = ''; const m = document.createElement('div'); m.className = 'modempty'; m.textContent = e.message; box.appendChild(m); }
}
function renderMods() { const b = $('#modlist'); b.dataset.id = editId; return renderModList(b, editId, renderMods); }
async function uploadMods(id, files, after) {
  let ok = 0;
  for (const f of files) {
    if (!/\.jar$/i.test(f.name)) { toast(`« ${f.name} » n'est pas un fichier .jar`); continue; }
    try { await moonlight.addMod(id, f); ok++; } catch (err) { toast(`${f.name} : ${err.message}`); }
  }
  if (ok) toast(ok + (ok > 1 ? ' mods ajoutés' : ' mod ajouté')); after();
}
function goFindMods(id) {
  cur = id; remember({ instance: id }); refreshPlay(); show('discover');
  const t = document.querySelector('.tab[data-t="mod"]'); if (t) t.click();
}
// Écran de l'instance (onglet Jouer)
function refreshPlayMods() {
  const box = $('#play-mods'); if (!box) return;
  if (!cur) { box.hidden = true; return; }
  box.hidden = false; const l = $('#pm-list'); l.dataset.id = cur;
  renderModList(l, cur, refreshPlayMods, $('#pm-count'));
}
$('#pm-add').onclick = () => $('#pm-file').click();
$('#pm-file').onchange = e => { const f = [...e.target.files]; e.target.value = ''; uploadMods(cur, f, refreshPlayMods); };
$('#pm-dir').onclick = () => moonlight.openFolder(cur, 'mods').catch(e => toast(e.message));
$('#pm-find').onclick = () => goFindMods(cur);
$('#ec').onclick = () => edlg.close();
$('#eok').onclick = async () => {
  const name = $('#en').value.trim(); if (!name) return $('#en').focus();
  try {
    await moonlight.updateInstance({ id: editId, name, version: $('#ev').value, vtype: vmap[$('#ev').value], loader: $('#el').value });
    edlg.close(); await loadInst(); refreshPlay(); toast('Instance enregistrée');
  } catch (e) { toast(e.message); }
};
$('#mod-add').onclick = () => $('#mod-file').click();
$('#mod-file').onchange = e => { const f = [...e.target.files]; e.target.value = ''; uploadMods(editId, f, renderMods); };
$('#mod-dir').onclick = () => moonlight.openFolder(editId, 'mods').catch(e => toast(e.message));
$('#mod-find').onclick = () => { edlg.close(); goFindMods(editId); };
