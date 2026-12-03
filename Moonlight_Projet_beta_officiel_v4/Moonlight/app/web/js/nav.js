// ----- Navigation -----
function show(view) {
  document.querySelectorAll('section').forEach(e => e.classList.toggle('on', e.id === view));
  document.querySelectorAll('.ri[data-view]').forEach(b => b.classList.toggle('on', b.dataset.view === view));
  document.querySelectorAll('.ii').forEach(b => b.classList.toggle('on', view === 'play' && b.dataset.id === cur));
}
document.querySelectorAll('.ri[data-view]').forEach(b => b.onclick = () => { if (b.dataset.view === 'play') { cur = null; remember({ instance: null }); } refreshPlay(); show(b.dataset.view); });
