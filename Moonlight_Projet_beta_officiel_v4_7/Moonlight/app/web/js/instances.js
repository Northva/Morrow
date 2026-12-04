// ----- Instances -----
async function loadInst() {
  insts = await moonlight.instances();
  const bar = $('#insts'); bar.innerHTML = '';
  insts.forEach(i => {
    const b = document.createElement('button');
    b.className = 'ii'; b.dataset.id = i.id; b.title = i.name; b.setAttribute('aria-label', i.name);
    b.textContent = i.name[0].toUpperCase(); b.style.background = color(i.name);
    b.onclick = () => pick(i.id);
    bar.appendChild(b);
  });
  renderLib();
}
function pick(id) { cur = id; remember({ instance: id }); refreshPlay(); show('play'); }
function refreshPlay() {
  const i = insts.find(x => x.id === cur);
  $('#play-title').textContent = i ? `${i.name} · ${i.version} ${i.loader}` : 'Jouer';
  $('#play-ver-row').style.display = i ? 'none' : 'flex';
  if (typeof refreshPlayMods === 'function') refreshPlayMods();
}
function renderLib() {
  const f = $('#iq').value.toLowerCase(); const g = $('#ilist'); g.innerHTML = '';
  const list = insts.filter(i => i.name.toLowerCase().includes(f));
  if (!list.length) g.textContent = 'Aucune instance. Crée-en une avec « Nouvelle instance ».';
  list.forEach(i => {
    const d = document.createElement('div'); d.className = 'card';
    const ic = document.createElement('div'); ic.className = 'ic'; ic.textContent = i.name[0].toUpperCase(); ic.style.background = color(i.name);
    const box = document.createElement('div');
    const h = document.createElement('h3'); h.textContent = i.name;
    const p = document.createElement('p'); p.textContent = `${i.version} · ${i.loader}`;
    const pl = document.createElement('button'); pl.className = 'go'; pl.textContent = 'Ouvrir';
    pl.onclick = () => pick(i.id);
    const ed = document.createElement('button'); ed.className = 'go sec'; ed.textContent = 'Modifier'; ed.onclick = () => openEdit(i.id);
    const del = document.createElement('button'); del.className = 'go sec'; del.textContent = 'Supprimer';
    del.onclick = async () => { if (confirm(`Supprimer « ${i.name} » et ses fichiers ?`)) { await moonlight.deleteInstance(i.id); if (cur === i.id) { cur = null; remember({ instance: null }); } await loadInst(); refreshPlay(); } };
    box.append(h, p, pl, ed, del); d.append(ic, box); g.appendChild(d);
  });
}
$('#iq').oninput = renderLib;

const dlg = $('#dlg');
const openDlg = () => { $('#dn').value = ''; dlg.showModal(); };
$('#add').onclick = openDlg; $('#add2').onclick = openDlg; $('#dc').onclick = () => dlg.close();
$('#dok').onclick = async () => {
  const name = $('#dn').value.trim(); if (!name) return $('#dn').focus();
  if (!$('#dv').value) return toast('Les versions de Minecraft ne sont pas encore chargées (vérifie ta connexion Internet).');
  try {
    const i = await moonlight.createInstance({ name, version: $('#dv').value, vtype: vmap[$('#dv').value], loader: $('#dl').value });
    dlg.close(); await loadInst(); pick(i.id); toast('Instance « ' + name + ' » créée');
  } catch (e) { toast('Création impossible : ' + e.message); }
};
