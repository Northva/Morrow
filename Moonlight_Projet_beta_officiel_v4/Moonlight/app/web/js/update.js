// ----- Mises à jour de Moonlight -----
let updBusy = false;
async function checkUpdate(manual) {
  if (updBusy) return;
  updBusy = true;
  const btn = $('#chkupd');
  if (manual) { btn.disabled = true; btn.textContent = 'Vérification…'; }
  try {
    const u = await moonlight.checkUpdate();
    $('#verinfo').textContent = 'Version ' + u.current + (u.latest ? ' · dernière : ' + u.latest : '');
    if (!u.enabled) {
      if (manual) { toast('Colle d\'abord l\'adresse des mises à jour ci-dessous.'); const f = $('#updurl'); f.scrollIntoView({ block: 'center' }); f.focus(); }
      return;
    }
    if (u.error) { if (manual) toast(u.error); return; }
    if (!u.available) { if (manual) toast('Moonlight est à jour (version ' + u.current + ').'); return; }
    const box = $('#upd');
    $('#upd-t').textContent = u.required ? `Mise à jour obligatoire : Moonlight ${u.latest}` : `Moonlight ${u.latest} est disponible`;
    $('#upd-n').textContent = u.notes || '';
    box.classList.toggle('req', !!u.required);
    $('#upd-later').style.display = u.required ? 'none' : '';
    $('#upd-install').style.display = u.canInstall ? '' : 'none';
    $('#upd-go').style.display = (u.url || u.canInstall) ? '' : 'none';
    $('#upd-go').className = u.canInstall ? 'go sec' : 'go';
    box.hidden = false;
  } catch (e) { if (manual) toast('Vérification impossible : ' + e.message); }
  finally { updBusy = false; btn.disabled = false; btn.textContent = 'Vérifier les mises à jour'; }
}
$('#upd-go').onclick = () => moonlight.openUpdate().catch(e => toast(e.message));
$('#upd-later').onclick = () => { $('#upd').hidden = true; };
$('#upd-install').onclick = async () => {
  const b = $('#upd-install'); b.disabled = true; b.textContent = 'Installation…';
  try {
    await moonlight.installUpdate();
    $('#upd-t').textContent = 'Mise à jour installée';
    $('#upd-n').textContent = 'Ferme puis rouvre Moonlight pour utiliser la nouvelle version.';
    $('#upd-install').style.display = 'none'; $('#upd-go').style.display = 'none'; $('#upd-later').style.display = '';
    $('#upd-later').textContent = 'OK';
  } catch (e) { toast(e.message); b.disabled = false; b.textContent = 'Installer la mise à jour'; }
};
$('#chkupd').onclick = () => checkUpdate(true);
window.fillUpdateField = () => { if (cfg.updateUrl) $('#updurl').value = cfg.updateUrl; };
$('#updsave').onclick = async () => {
  try {
    const r = await moonlight.setUpdateUrl($('#updurl').value);
    $('#updurl').value = r.url || ''; cfg.updateUrl = r.url || '';
    toast(r.url ? 'Adresse enregistrée. Vérification…' : 'Adresse supprimée.');
    if (r.url) checkUpdate(true); else $('#verinfo').textContent = '';
  } catch (e) { toast(e.message); }
};
checkUpdate(false);
