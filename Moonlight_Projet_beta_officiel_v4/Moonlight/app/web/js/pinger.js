// Signal de vie : un Worker n'est pas ralenti quand la fenêtre est réduite ou masquée
setInterval(() => postMessage(1), 2000);
