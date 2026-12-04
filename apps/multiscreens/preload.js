// MultiScrEEns dla Windows - most miedzy oknem a glownym procesem (tylko te funkcje, nic wiecej)
const { contextBridge, ipcRenderer } = require('electron');
contextBridge.exposeInMainWorld('ms', {
  ekrany: () => ipcRenderer.invoke('ms:ekrany'),
  sterownikStan: () => ipcRenderer.invoke('ms:sterownik-stan'),
  sterownik: (akcja) => ipcRenderer.invoke('ms:sterownik', akcja),
  ustawieniaEkranu: () => ipcRenderer.invoke('ms:ustawienia-ekranu'),
  start: (o) => ipcRenderer.invoke('ms:start', o),
  stop: () => ipcRenderer.invoke('ms:stop'),
  klatka: (buf) => ipcRenderer.send('ms:klatka', buf),
  tekst: (o) => ipcRenderer.send('ms:tekst', o),
  dotyk: (m) => ipcRenderer.send('ms:dotyk', m),
  onZdarzenie: (cb) => ipcRenderer.on('ms:zdarzenie', (e, m) => cb(m)),
  onInfo: (cb) => ipcRenderer.on('ms:info', (e, t) => cb(t))
});
