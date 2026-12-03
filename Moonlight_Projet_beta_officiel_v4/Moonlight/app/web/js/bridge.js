// Pont avec le moteur Windows de Moonlight (PowerShell)
const api = (name, data) => fetch('/api/' + name, { method: 'POST', headers: { 'X-Moonlight': '1' }, body: JSON.stringify(data || {}) })
  .then(async r => { let j = {}; try { j = await r.json(); } catch (e) {} if (!r.ok) throw new Error(j.error || 'Erreur'); return j; });
window.moonlight = {
  versions: () => api('versions'), login: () => api('login'), session: () => api('session'), getSettings: () => api('getSettings'), saveSettings: o => api('saveSettings', o), logout: () => api('logout'), launch: o => api('launch', o), search: o => api('search', o),
  install: o => api('install', o), instances: () => api('instances').then(r => Array.isArray(r) ? r : (r && Array.isArray(r.value) ? r.value : (r && r.id ? [r] : []))), createInstance: o => api('createInstance', o),
  deleteInstance: id => api('deleteInstance', { id }),
  updateInstance: o => api('updateInstance', o), listMods: id => api('listMods', { id }), deleteMod: (id, name) => api('deleteMod', { id, name }),
  toggleMod: (id, name) => api('toggleMod', { id, name }), openFolder: (id, sub) => api('openFolder', { id, sub }),
  addMod: (id, file) => fetch('/api/addMod?id=' + encodeURIComponent(id) + '&name=' + encodeURIComponent(file.name), { method: 'POST', headers: { 'X-Moonlight': '1' }, body: file })
    .then(async r => { let j = {}; try { j = await r.json(); } catch (e) {} if (!r.ok) throw new Error(j.error || 'Erreur'); return j; }),
  checkUpdate: () => api('checkUpdate'), openUpdate: () => api('openUpdate'),
  setUpdateUrl: url => api('setUpdateUrl', { url }), installUpdate: () => api('installUpdate'), removeWallpaper: () => api('removeWallpaper'),
  setWallpaper: file => fetch('/api/setWallpaper?name=' + encodeURIComponent(file.name), { method: 'POST', headers: { 'X-Moonlight': '1' }, body: file })
    .then(async r => { let j = {}; try { j = await r.json(); } catch (e) {} if (!r.ok) throw new Error(j.error || 'Erreur'); return j; }),
  onLog: cb => { let since = 0; setInterval(async () => { try { const r = await api('log', { since }); since = r.next;
    r.lines.forEach(m => { if (m.startsWith('CODE:')) { if (window.onLoginCode) window.onLoginCode(m.slice(5)); } else cb(m); }); } catch (e) {} }, 600); }
};
let pingFails = 0;
const ping = () => api('ping').then(() => { pingFails = 0; }).catch(() => { if (++pingFails === 3) toast('Le moteur de Moonlight est arrêté. Ferme et relance Moonlight.'); });
try { new Worker('/js/pinger.js').onmessage = ping; } catch (e) { setInterval(ping, 2000); }
ping();
// Fenêtre fermée : on prévient le moteur pour qu'il s'arrête tout de suite
addEventListener('pagehide', () => { try { fetch('/api/bye', { method: 'POST', headers: { 'X-Moonlight': '1' }, body: '{}', keepalive: true }); } catch (e) {} });
document.getElementById('cfsave').onclick = async () => { try { await api('setKey', { key: document.getElementById('cfkey').value }); toast('Clé CurseForge enregistrée'); } catch (e) { toast(e.message); } };
