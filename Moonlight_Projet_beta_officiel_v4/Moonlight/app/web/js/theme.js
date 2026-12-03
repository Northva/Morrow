// ----- Thème jour / nuit -----
const ICONS = {
  light: '<svg viewBox="0 0 24 24"><path d="M20 14.5A8.5 8.5 0 1 1 9.5 4a7 7 0 0 0 10.5 10.5z"/></svg>',
  dark: '<svg viewBox="0 0 24 24"><circle cx="12" cy="12" r="4"/><path d="M12 3v2M12 19v2M3 12h2M19 12h2M5.6 5.6L7 7M17 17l1.4 1.4M5.6 18.4L7 17M17 7l1.4-1.4"/></svg>'
};
function applyTheme(t, save) {
  document.documentElement.dataset.theme = t;
  localStorage.setItem('moonlight-theme', t); if (save) remember({ theme: t });
  $('#theme').innerHTML = ICONS[t];
  $('#theme').title = t === 'dark' ? 'Passer en mode jour' : 'Passer en mode nuit';
  document.querySelectorAll('#themes .chip').forEach(c => c.classList.toggle('on', c.dataset.th === t));
}
$('#theme').onclick = () => applyTheme(document.documentElement.dataset.theme === 'dark' ? 'light' : 'dark', true);
document.querySelectorAll('#themes .chip').forEach(c => c.onclick = () => applyTheme(c.dataset.th, true));
applyTheme(localStorage.getItem('moonlight-theme') || (matchMedia('(prefers-color-scheme: dark)').matches ? 'dark' : 'light'));
