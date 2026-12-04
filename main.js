// MikroAplikacje - MikroStudios (Windows, Linux). Jedna apka na paczke: ktora - mowi pole "mikroApp" w package.json
// (wpisuje je zbuduj.mjs). Bez parametru (npm start) otwiera apke podana po "--", np. npm start -- kalkulator.
const { app, BrowserWindow, shell } = require('electron');
const path = require('path');
const pkg = require('./package.json');

// MultiScrEEns (tylko Windows) ma wlasny glowny proces: serwer, dotyk, wirtualny monitor
if ((pkg.mikroApp || process.argv.slice(2).find((a) => a === 'multiscreens')) === 'multiscreens') require('./apps/multiscreens/glowny.js');
else zwyklaApka();

function zwyklaApka() {

  const APPS = {
    notatnik: { title: 'Notatnik', w: 1000, h: 680 },
    kalkulator: { title: 'Kalkulator', w: 760, h: 620 },
    stoper: { title: 'Stoper i minutnik', w: 640, h: 760 },
    zadania: { title: 'Lista zadań', w: 640, h: 760 }
  };
  const id = pkg.mikroApp || process.argv.slice(2).find((a) => APPS[a]) || 'notatnik';
  const meta = APPS[id];

  // osobne dane (notatki, zadania) dla kazdej apki
  app.setName(pkg.productName && pkg.mikroApp ? pkg.productName : 'Mikro-' + id);
  if (!app.requestSingleInstanceLock()) app.quit();

  let win = null;
  function create() {
    win = new BrowserWindow({
      width: meta.w, height: meta.h, minWidth: 360, minHeight: 480,
      backgroundColor: '#06231a', title: meta.title, autoHideMenuBar: true,
      icon: path.join(__dirname, 'apps', id, 'icon.png'),
      // minutnik ma dzwonic tez wtedy, gdy okno jest schowane
      webPreferences: { contextIsolation: true, sandbox: true, backgroundThrottling: false }
    });
    win.loadFile(path.join(__dirname, 'apps', id, 'index.html'));
    win.webContents.setWindowOpenHandler(({ url }) => { if (/^https?:/.test(url)) shell.openExternal(url); return { action: 'deny' }; });
    win.webContents.on('will-navigate', (e) => e.preventDefault());
  }
  app.on('second-instance', () => { if (win) { if (win.isMinimized()) win.restore(); win.focus(); } });
  app.whenReady().then(create);
  app.on('window-all-closed', () => app.quit());
}
