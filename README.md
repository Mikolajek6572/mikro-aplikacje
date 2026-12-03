# MikroAplikacje

Przydatne apki od MikroStudios na **Windows, Linuxa i tablet Startax** (bez macOS). Instaluje się je z launchera Jajferkag albo ze Sklepu Startax na tablecie (w obu leżą w folderze **Aplikacje**).

| Apka | Co robi |
|---|---|
| **Notatnik** | Notatki, które zapisują się same: szukanie, przypinanie, kolory, zapis do .txt |
| **Kalkulator** | Nawiasy, procenty, potęgi, pierwiastek, historia wyników, obsługa z klawiatury |
| **Stoper i minutnik** | Stoper z międzyczasami (najszybszy/najwolniejszy), minutnik z dzwonkiem i miganiem |
| **Lista zadań** | Zadania do odhaczenia, ważne z gwiazdką, filtry, pasek postępu, usuwanie zrobionych |

## Budowa

- `apps/<apka>/index.html`: wersja na komputer (Electron, `main.js`).
- `startax/<apka>/main.qml`: wersja na tablet (QML, uruchamiana przez `qmlscene`).
- Kalkulator liczy tym samym plikiem `apps/kalkulator/licz.js` na obu.

```
npm install
npm start -- kalkulator     # podglad jednej apki
node zbuduj.mjs             # dist/: <Apka>-<wersja>-win.zip, -linux.tar.gz, -startax.tar.gz
node wydanie.mjs "co nowego"   # wydanie na GitHubie ze wszystkimi paczkami
python narzedzia/grafiki.py # ikony i okladki
```
