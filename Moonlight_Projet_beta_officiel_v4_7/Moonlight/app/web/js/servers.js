// ----- Serveurs Minecraft (gratuits, sur ton PC) : console, fichiers, logs, mods -----
(function () {
  let list = [], cur = null, tab = 'console', pos = -1, busy = false, path = '', editing = null, ticking = false;
  const hist = []; let hi = -1;
  const LABEL = { paper: 'Paper', fabric: 'Fabric', vanilla: 'Vanilla' };
  const el = (tag, cls, txt) => { const e = document.createElement(tag); if (cls) e.className = cls; if (txt != null) e.textContent = txt; return e; };
  const fmt = (n) => n > 1048576 ? (n / 1048576).toFixed(1) + ' Mo' : n > 1024 ? Math.round(n / 1024) + ' Ko' : n + ' o';
  const noAnsi = (t) => t.replace(/\x1b\[[0-9;?]*[A-Za-z]/g, '').replace(/§./g, '');
  const err = (e) => toast(e && e.message ? e.message : String(e));
  const here = () => !!document.querySelector('#servers.on');
  const info = () => list.find(x => x.id === cur);

  // ----- versions de Minecraft (reprend celles déjà chargées par Moonlight) -----
  function fillVersions() {
    const sel = $('#sv-ver');
    if (sel.options.length && sel.options[0].value) return;
    sel.textContent = '';
    const rel = Object.keys(vmap).filter(k => vmap[k] === 'release');
    rel.forEach(v => sel.appendChild(new Option(v, v)));
    if (!rel.length) { sel.appendChild(new Option('Chargement des versions…', '')); setTimeout(() => { if (here()) fillVersions(); }, 2500); }
  }

  // ----- liste des serveurs -----
  async function load() {
    try { const r = await moonlight.serverList(); list = r.servers || []; } catch (e) { err(e); list = []; }
    const box = $('#sv-list'); box.textContent = '';
    if (!list.length) box.appendChild(el('p', 'label', 'Aucun serveur pour le moment. Crée le premier ci-dessous.'));
    list.forEach(sv => {
      const card = el('div', 'card sv-card');
      card.appendChild(el('div', 'ic', (sv.name || '?').charAt(0).toUpperCase()));
      card.lastChild.style.background = color(sv.name || '?');
      const body = el('div', 'body');
      body.appendChild(el('h3', '', sv.name));
      const st = el('p', '');
      const dot = el('span', 'dot' + (sv.running ? ' on' : '')); st.appendChild(dot);
      st.appendChild(document.createTextNode((sv.running ? 'En ligne' : 'Arrêté') + ' · ' + (sv.pack ? 'Modpack ' + sv.pack + ' · ' : '') + (LABEL[sv.type] || sv.type) + ' ' + sv.version + ' · port ' + sv.port + ' · ' + sv.ram + ' Go'));
      body.appendChild(st);
      card.appendChild(body);
      const b = el('button', 'go', 'Ouvrir'); b.onclick = () => openDetail(sv.id);
      card.appendChild(b);
      box.appendChild(card);
    });
    const used = list.map(x => x.port); let p = 25565; while (used.includes(p)) p++;
    if (!$('#sv-port').dataset.touched) $('#sv-port').value = p;
    fillVersions(); fillPick();
    if (cur && info()) setState(info().running);
  }
  $('#sv-port').oninput = () => { $('#sv-port').dataset.touched = '1'; };

  // ----- sélecteur de serveur (en haut) -----
  function fillPick() {
    const sel = $('#sv-pick'); sel.textContent = '';
    sel.appendChild(new Option('Tous mes serveurs / nouveau serveur', ''));
    list.forEach(sv => sel.appendChild(new Option((sv.running ? '● ' : '○ ') + sv.name + ' (' + (LABEL[sv.type] || sv.type) + ' ' + sv.version + ')', sv.id)));
    sel.value = (cur && info()) ? cur : '';
    $('#sv-pickrow').hidden = !list.length;
  }
  function backToList() { cur = null; $('#sv-detail').hidden = true; $('#sv-list-view').hidden = false; load(); }
  $('#sv-pick').onchange = () => { const v = $('#sv-pick').value; if (v) openDetail(v); else backToList(); };
  $('#sv-new').onclick = () => { backToList(); setTimeout(() => $('#sv-name').focus(), 50); };

  // ----- création -----
  moonlight.onLog(m => { if (busy) $('#sv-msg').textContent = m; });
  $('#sv-create').onclick = async () => {
    if (busy) return;
    const o = { name: $('#sv-name').value.trim() || 'Mon serveur', type: $('#sv-type').value, version: $('#sv-ver').value, ram: +$('#sv-ram').value, port: +$('#sv-port').value, eula: $('#sv-eula').checked };
    if (!o.version) { toast('Choisis une version de Minecraft.'); return; }
    if (!o.eula) { toast('Accepte le CLUF de Minecraft pour continuer.'); return; }
    busy = true; $('#sv-create').disabled = true; $('#sv-msg').textContent = 'Création en cours… (téléchargement du serveur et de Java)';
    try {
      const r = await moonlight.serverCreate(o);
      toast('Serveur créé'); $('#sv-name').value = ''; $('#sv-msg').textContent = '';
      await load(); openDetail(r.id);
    } catch (e) { $('#sv-msg').textContent = ''; err(e); }
    finally { busy = false; $('#sv-create').disabled = false; }
  };

  // ----- création depuis un modpack -----
  let mode = 'plain';
  function setMode(m) {
    mode = m;
    document.querySelectorAll('#sv-mode .tab').forEach(b => b.classList.toggle('on', b.dataset.m === m));
    const pack = m === 'pack';
    $('#sv-type').style.display = pack ? 'none' : ''; $('#sv-ver').style.display = pack ? 'none' : '';
    $('#sv-packbox').hidden = !pack; $('#sv-create').style.display = pack ? 'none' : '';
    if (pack && +$('#sv-ram').value < 4) $('#sv-ram').value = '4';
    if (pack && !$('#sv-presults').childElementCount) searchPacks();
  }
  document.querySelectorAll('#sv-mode .tab').forEach(b => b.onclick = () => setMode(b.dataset.m));
  async function searchPacks() {
    const box = $('#sv-presults'); $('#sv-pmsg').textContent = 'Recherche…'; box.textContent = '';
    try {
      const items = await moonlight.search({ provider: 'modrinth', type: 'modpack', query: $('#sv-pq').value, category: '', resolution: '', loader: 'fabric', version: '' });
      $('#sv-pmsg').textContent = items.length ? '' : 'Aucun résultat. Essaie un autre mot.';
      items.forEach(it => {
        const d = el('div', 'card');
        const img = el('img'); if (it.icon) img.src = it.icon; img.alt = '';
        const body = el('div', 'body');
        body.appendChild(el('h3', '', it.title + (it.author ? ' · ' + it.author : '')));
        body.appendChild(el('p', '', it.desc || ''));
        const b = el('button', 'go', 'Créer le serveur');
        b.onclick = () => createFromPack(it, b);
        body.appendChild(b); d.append(img, body); box.appendChild(d);
      });
    } catch (e) { $('#sv-pmsg').textContent = e.message || String(e); }
  }
  $('#sv-psearch').onclick = searchPacks;
  $('#sv-pq').onkeydown = e => { if (e.key === 'Enter') searchPacks(); };
  async function createFromPack(it, btn) {
    if (busy) return;
    if (!$('#sv-eula').checked) { toast('Accepte le CLUF de Minecraft pour continuer.'); return; }
    const o = { id: it.id, title: it.title, name: $('#sv-name').value.trim() || it.title, ram: +$('#sv-ram').value, port: +$('#sv-port').value, eula: true };
    busy = true; const old = btn.textContent; btn.textContent = 'Création…';
    document.querySelectorAll('#sv-presults .go').forEach(x => x.disabled = true);
    $('#sv-msg').textContent = 'Création en cours… (téléchargement du modpack, de Fabric, de Java et des mods : cela peut prendre plusieurs minutes)';
    try {
      const r = await moonlight.serverFromPack(o);
      toast('Serveur créé'); $('#sv-name').value = ''; $('#sv-msg').textContent = '';
      await load(); openDetail(r.id);
    } catch (e) { $('#sv-msg').textContent = ''; err(e); }
    finally { busy = false; btn.textContent = old; document.querySelectorAll('#sv-presults .go').forEach(x => x.disabled = false); }
  }

  // ----- fiche d'un serveur -----
  function setState(running) {
    const sv = info(); if (sv) { const was = sv.running; sv.running = running; if (was !== running) fillPick(); }
    $('#sv-state').textContent = running ? 'En ligne' : 'Arrêté';
    $('#sv-state').prepend(Object.assign(el('span', 'dot' + (running ? ' on' : '')), {}));
    $('#sv-start').disabled = running;
    $('#sv-stop').disabled = !running; $('#sv-kill').disabled = !running;
    $('#sv-del').disabled = running;
  }
  function openDetail(id) {
    cur = id; pos = -1; path = ''; editing = null;
    const sv = info(); if (!sv) return;
    $('#sv-list-view').hidden = true; $('#sv-detail').hidden = false;
    $('#sv-title').textContent = sv.name;
    $('#sv-addr').textContent = (LABEL[sv.type] || sv.type) + ' ' + sv.version + ' · adresse pour jouer : localhost' + (sv.port === 25565 ? '' : ':' + sv.port) + ' · ' + sv.ram + ' Go de mémoire';
    $('#sv-out').textContent = ''; $('#sv-cmd').value = '';
    $('#sv-pick').value = id; setState(!!sv.running); setTab('console'); tick();
  }
  $('#sv-back').onclick = backToList;
  function setTab(t) {
    tab = t;
    document.querySelectorAll('#sv-tabs .tab').forEach(b => b.classList.toggle('on', b.dataset.st === t));
    ['console', 'files', 'logs', 'mods', 'net'].forEach(n => { $('#svt-' + n).hidden = n !== t; });
    if (t === 'files') loadFiles(path);
    if (t === 'logs') loadLogs();
    if (t === 'mods') loadMods();
    if (t === 'net') loadNet();
    if (t === 'console') { const o = $('#sv-out'); o.scrollTop = o.scrollHeight; }
  }
  document.querySelectorAll('#sv-tabs .tab').forEach(b => b.onclick = () => setTab(b.dataset.st));

  // ----- démarrer / arrêter -----
  $('#sv-start').onclick = async () => {
    const b = $('#sv-start'); b.disabled = true; b.textContent = 'Démarrage…';
    try { await moonlight.serverStart(cur); setState(true); setTab('console'); toast('Le serveur démarre…'); }
    catch (e) { err(e); setState(false); }
    finally { b.textContent = 'Démarrer'; }
  };
  $('#sv-stop').onclick = async () => { try { await moonlight.serverStop(cur, false); toast('Arrêt en cours…'); } catch (e) { err(e); } };
  $('#sv-kill').onclick = async () => {
    if (!confirm('Forcer l\'arrêt peut faire perdre les dernières modifications du monde. Continuer ?')) return;
    try { await moonlight.serverStop(cur, true); toast('Serveur arrêté de force'); } catch (e) { err(e); }
  };
  $('#sv-folder').onclick = () => moonlight.serverOpen(cur).catch(err);
  $('#sv-del').onclick = async () => {
    const sv = info(); if (!sv) return;
    if (!confirm('Supprimer le serveur « ' + sv.name + ' » et son monde ? Cette action est définitive.')) return;
    try { await moonlight.serverDelete(cur); toast('Serveur supprimé'); backToList(); } catch (e) { err(e); }
  };

  // ----- console -----
  async function tick() {
    if (!cur || !here() || ticking) return;
    ticking = true;
    try {
      const r = await moonlight.serverConsole(cur, pos);
      const o = $('#sv-out');
      if (pos === -1) o.textContent = '';
      pos = r.pos;
      if (r.text) {
        const near = o.scrollHeight - o.scrollTop - o.clientHeight < 90;
        o.textContent += noAnsi(r.text);
        if (o.textContent.length > 300000) o.textContent = o.textContent.slice(-200000);
        if (near) o.scrollTop = o.scrollHeight;
      }
      const sv = info(); if (!sv || sv.running !== r.running) setState(r.running);
    } catch (e) { /* le moteur est peut-être occupé : on réessaie */ }
    ticking = false;
  }
  setInterval(tick, 1000);
  async function send() {
    const c = $('#sv-cmd').value.trim(); if (!c) return;
    try {
      const r = await moonlight.serverCommand(cur, c); hist.push(c); hi = hist.length; $('#sv-cmd').value = '';
      const o = $('#sv-out'); o.textContent += '> ' + c + '\n' + (r.output ? noAnsi(r.output) + '\n' : ''); o.scrollTop = o.scrollHeight;
      setTimeout(tick, 250);
    } catch (e) { err(e); }
  }
  $('#sv-send').onclick = send;
  $('#sv-cmd').onkeydown = (e) => {
    if (e.key === 'Enter') send();
    else if (e.key === 'ArrowUp' && hist.length) { hi = Math.max(0, hi - 1); $('#sv-cmd').value = hist[hi]; e.preventDefault(); }
    else if (e.key === 'ArrowDown' && hist.length) { hi = Math.min(hist.length, hi + 1); $('#sv-cmd').value = hist[hi] || ''; e.preventDefault(); }
  };

  // ----- fichiers -----
  async function loadFiles(p) {
    try {
      const r = await moonlight.serverFiles(cur, p); path = r.path || '';
      const cr = $('#sv-crumbs'); cr.textContent = '';
      const root = el('button', 'crumb', 'Dossier du serveur'); root.onclick = () => loadFiles(''); cr.appendChild(root);
      let acc = '';
      path.split('/').filter(Boolean).forEach(part => {
        acc += (acc ? '/' : '') + part; const to = acc;
        cr.appendChild(el('span', '', ' / ')); const c = el('button', 'crumb', part); c.onclick = () => loadFiles(to); cr.appendChild(c);
      });
      const box = $('#sv-files'); box.textContent = '';
      (r.files || []).forEach(f => {
        const row = el('div', 'sv-row');
        const full = (path ? path + '/' : '') + f.name;
        const nm = el('button', 'nm', (f.dir ? '▸ ' : '') + f.name);
        nm.onclick = () => f.dir ? loadFiles(full) : openFile(full);
        row.appendChild(nm);
        row.appendChild(el('span', 'sz', f.dir ? '' : fmt(f.size)));
        const del = el('button', 'go sec', 'Supprimer');
        del.onclick = async () => {
          if (!confirm('Supprimer « ' + f.name + ' » ?')) return;
          try { await moonlight.serverRemove(cur, full); loadFiles(path); } catch (e) { err(e); }
        };
        row.appendChild(del);
        box.appendChild(row);
      });
      if (!(r.files || []).length) box.appendChild(el('p', 'label', 'Ce dossier est vide.'));
    } catch (e) { err(e); }
  }
  async function openFile(full) {
    try {
      const r = await moonlight.serverRead(cur, full);
      editing = full;
      $('#sv-edname').textContent = full + (r.truncated ? ' (fin du fichier seulement)' : '') + (r.editable ? '' : ' · lecture seule');
      $('#sv-edtext').value = r.text; $('#sv-edtext').readOnly = !r.editable; $('#sv-edsave').style.display = r.editable ? '' : 'none';
      $('#sv-editor').hidden = false; $('#sv-editor').scrollIntoView({ block: 'nearest' });
    } catch (e) { err(e); }
  }
  $('#sv-edsave').onclick = async () => {
    try { await moonlight.serverWrite(cur, editing, $('#sv-edtext').value); toast('Fichier enregistré'); } catch (e) { err(e); }
  };
  $('#sv-edclose').onclick = () => { $('#sv-editor').hidden = true; editing = null; };

  // ----- logs -----
  async function loadLogs() {
    const sel = $('#sv-logsel'), keep = sel.value;
    try {
      const r = await moonlight.serverLogs(cur);
      sel.textContent = '';
      (r.logs || []).forEach(l => sel.appendChild(new Option(l.name + ' · ' + l.time + ' · ' + fmt(l.size), l.path)));
      if (!(r.logs || []).length) { $('#sv-logout').textContent = 'Aucun log pour le moment. Démarre le serveur pour en créer.'; return; }
      if (keep && [...sel.options].some(o => o.value === keep)) sel.value = keep;
      showLog();
    } catch (e) { err(e); }
  }
  async function showLog() {
    const o = $('#sv-logout');
    try { const r = await moonlight.serverRead(cur, $('#sv-logsel').value); o.textContent = noAnsi(r.text); o.scrollTop = o.scrollHeight; }
    catch (e) { o.textContent = e.message; }
  }
  $('#sv-logsel').onchange = showLog;
  $('#sv-logrefresh').onclick = loadLogs;

  // ----- mods / plugins -----
  async function loadMods() {
    try {
      const r = await moonlight.serverMods(cur);
      const box = $('#sv-modlist'); box.textContent = '';
      $('#sv-modbtns').style.display = r.supported ? '' : 'none';
      if (!r.supported) { $('#sv-modnote').textContent = 'Le type Vanilla ne gère ni mods ni plugins. Crée un serveur Paper (plugins) ou Fabric (mods) pour en ajouter.'; return; }
      $('#sv-modnote').textContent = r.kind === 'mods'
        ? 'Mods Fabric du serveur (dossier mods). Beaucoup de mods demandent aussi Fabric API. Redémarre le serveur après un changement.'
        : 'Plugins Paper du serveur (dossier plugins). Redémarre le serveur après un changement.';
      (r.mods || []).forEach(m => {
        const row = el('div', 'sv-row' + (m.enabled ? '' : ' off'));
        row.appendChild(el('span', 'nm', m.name.replace(/\.disabled$/, '')));
        row.appendChild(el('span', 'sz', fmt(m.size)));
        const tg = el('button', 'go sec', m.enabled ? 'Désactiver' : 'Activer');
        tg.onclick = async () => { try { await moonlight.serverToggleMod(cur, m.name); loadMods(); } catch (e) { err(e); } };
        const del = el('button', 'go sec', 'Supprimer');
        del.onclick = async () => { if (!confirm('Supprimer « ' + m.name + ' » ?')) return; try { await moonlight.serverDeleteMod(cur, m.name); loadMods(); } catch (e) { err(e); } };
        row.appendChild(tg); row.appendChild(del); box.appendChild(row);
      });
      if (!(r.mods || []).length) box.appendChild(el('p', 'label', 'Aucun fichier pour le moment.'));
    } catch (e) { err(e); }
  }
  $('#sv-modadd').onclick = () => $('#sv-modfile').click();
  $('#sv-modfile').onchange = async (e) => {
    const files = [...e.target.files]; e.target.value = '';
    for (const f of files) {
      try { await moonlight.addServerMod(cur, f); toast(f.name + ' ajouté'); } catch (x) { err(x); }
    }
    loadMods();
  };

  // ----- connexion : adresses du serveur -----
  function copyText(t) {
    const ok = () => toast('Copié : ' + t);
    if (navigator.clipboard && navigator.clipboard.writeText) navigator.clipboard.writeText(t).then(ok, () => toast('Copie impossible : ' + t));
    else toast(t);
  }
  function ipRow(label, value) {
    const row = el('div', 'sv-row');
    row.appendChild(el('span', 'tag', label));
    row.appendChild(el('span', 'nm ip', value));
    const c = el('button', 'go sec', 'Copier'); c.onclick = () => copyText(row.querySelector('.ip').textContent);
    row.appendChild(c);
    return row;
  }
  async function loadNet() {
    const box = $('#sv-netbox'); box.textContent = '';
    try {
      const r = await moonlight.serverNet(cur), port = r.port, suffix = port === 25565 ? '' : ':' + port;
      box.appendChild(ipRow('Sur ce PC', 'localhost' + suffix));
      (r.lan || []).forEach(n => box.appendChild(ipRow('Réseau local (' + n.name + ')', n.ip + suffix)));
      const pub = ipRow('À distance (IP publique)', 'non affichée');
      const btn = el('button', 'go sec', 'Afficher');
      btn.onclick = async () => {
        btn.disabled = true;
        try { const x = await moonlight.publicIp(); pub.querySelector('.ip').textContent = x.ip + suffix; btn.remove(); }
        catch (e) { err(e); btn.disabled = false; }
      };
      pub.insertBefore(btn, pub.lastChild);
      box.appendChild(pub);
      const sv = info();
      box.appendChild(el('p', 'label', 'Port du serveur : ' + port + (sv && sv.port !== port ? ' (modifié dans server.properties)' : '') + ' · ' + (sv && sv.running ? 'le serveur est en ligne.' : 'le serveur est arrêté : démarre-le pour pouvoir te connecter.')));
    } catch (e) { err(e); }
  }

  // ----- entrée dans l'onglet -----
  document.querySelector('.ri[data-view="servers"]').addEventListener('click', () => { fillVersions(); load(); });
})();
