// ----- Jouer / réglages -----
const bar = $('#bar');
$('#play-btn').onclick = async () => {
  $('#play-btn').disabled = true; $('#msg').textContent = 'Préparation du jeu…';
  bar.classList.add('on', 'wait'); $('#bar i').style.width = '0';
  try {
    await moonlight.launch({ instanceId: cur, version: $('#ver').value, vtype: vmap[$('#ver').value], ram: +$('#ram').value });
    bar.classList.remove('wait'); $('#bar i').style.width = '100%'; $('#msg').textContent = 'Minecraft démarre.';
  } catch (e) { $('#msg').textContent = e.message; bar.classList.remove('wait'); }
  setTimeout(() => bar.classList.remove('on'), 2500);
  $('#play-btn').disabled = false;
};
$('#ram').onchange = () => remember({ ram: +$('#ram').value });
$('#ver').onchange = () => remember({ version: $('#ver').value });
// ----- Compte Microsoft -----
let loginPending = false;
function setAccount(name) {
  const b = $('#login'), av = b.querySelector('.av');
  if (name) {
    av.textContent = name[0].toUpperCase(); av.style.background = color(name);
    b.classList.add('in'); b.lastElementChild.textContent = name; b.title = 'Connecté · clique pour te déconnecter';
  } else {
    av.textContent = '?'; av.style.background = ''; b.classList.remove('in');
    b.lastElementChild.textContent = 'Se connecter'; b.title = 'Compte Microsoft avec Minecraft Java acheté';
  }
}
// Fenêtre qui affiche le code à saisir sur microsoft.com/link
const codeDlg = $('#codedlg');
window.onLoginCode = (data) => {
  if (!loginPending) return;
  const [code, url] = data.split('|');
  $('#codeval').textContent = code;
  $('#codeopen').onclick = () => window.open(url, '_blank');
  $('#codecopy').onclick = () => { try { navigator.clipboard.writeText(code); toast('Code copié'); } catch (e) {} };
  try { navigator.clipboard.writeText(code); } catch (e) {}
  if (!codeDlg.open) codeDlg.showModal();
};
$('#codeclose').onclick = () => codeDlg.close();
$('#login').onclick = async () => {
  const b = $('#login');
  if (b.classList.contains('in')) {
    if (confirm('Se déconnecter de ' + b.lastElementChild.textContent + ' ?')) { try { await moonlight.logout(); } catch (e) {} setAccount(null); toast('Déconnecté'); }
    return;
  }
  b.disabled = true; loginPending = true; b.lastElementChild.textContent = 'Connexion…';
  try {
    const u = await moonlight.login();
    setAccount(u.name); toast('Connecté : ' + u.name);
  } catch (e) { setAccount(null); toast('Connexion impossible : ' + e.message); }
  loginPending = false; if (codeDlg.open) codeDlg.close();
  b.disabled = false;
};
// Reconnexion automatique si une session est gardée
moonlight.session().then(u => { if (u && u.name) setAccount(u.name); }).catch(() => {});
moonlight.onLog(m => {
  $('#msg').textContent = m;
  const r = m.match(/(\d+)\/(\d+)/);
  if (r && +r[2]) { bar.classList.remove('wait'); $('#bar i').style.width = (r[1] / r[2] * 100) + '%'; }
});
