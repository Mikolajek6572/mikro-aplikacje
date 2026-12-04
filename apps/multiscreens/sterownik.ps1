# MultiScrEEns - instalacja / usuniecie wirtualnego monitora (Virtual Display Driver, MIT, github.com/VirtualDrivers).
# Uruchamiane jako administrator (Windows pyta o zgode). Apka podmienia __AKCJA__, __LOG__ i __XML__.
# Pliki sa pobierane z GitHuba i sprawdzane suma SHA-256 - inna paczka zostanie odrzucona.
$ErrorActionPreference = 'Stop'
$akcja = '__AKCJA__'
$log = '__LOG__'
$dir = 'C:\VirtualDisplayDriver'
$hwid = 'Root\MttVDD'
function Zapisz($t) { [IO.File]::WriteAllText($log, $t, (New-Object Text.UTF8Encoding $false)) }

$arm = $env:PROCESSOR_ARCHITECTURE -eq 'ARM64'
$VDD_URL = if ($arm) { 'https://github.com/VirtualDrivers/Virtual-Display-Driver/releases/download/26.12.3/VirtualDisplayDriver-ARM64.Driver.Only.zip' } else { 'https://github.com/VirtualDrivers/Virtual-Display-Driver/releases/download/26.12.3/VirtualDisplayDriver-x64.Driver.Only.zip' }
$VDD_SHA = if ($arm) { '7CAB01391C58219FD37D04D01114A1F9B55241C321B3B0B074FFBAA3868C2274' } else { '9238068C6288E05445381E7BFB111D71E1A554D44F5F9293D5156D181C83C066' }
$NEF_URL = 'https://github.com/nefarius/nefcon/releases/download/v1.21.1/nefcon_v1.21.1.zip'
$NEF_SHA = '28292F4B1417484DB6AD23C47FFC18EA99D3DE3BDB3BBBE60C8ED11703A3780A'

function Pobierz($url, $sha, $plik) {
    Invoke-WebRequest -Uri $url -OutFile $plik -UseBasicParsing
    $h = (Get-FileHash -Algorithm SHA256 $plik).Hash
    if ($h -ne $sha) { throw "Zla suma kontrolna pliku $url - przerywam" }
}
function Nefcon($argumenty) {
    $exe = Get-ChildItem -Recurse -Filter nefconw.exe (Join-Path $dir 'nefcon') |
        Where-Object { $_.FullName -match $(if ($arm) { '\\ARM64\\' } else { '\\x64\\' }) } | Select-Object -First 1
    if (-not $exe) { throw 'Brak nefconw.exe' }
    $p = Start-Process -FilePath $exe.FullName -ArgumentList $argumenty -Wait -PassThru -WindowStyle Hidden
    return $p.ExitCode
}

try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    if ($akcja -eq 'usun') {
        $kod = Nefcon @('remove', $hwid)
        Zapisz ("OK usuniety (" + $kod + ")")
        exit 0
    }
    $tmp = Join-Path $env:TEMP ('multiscreens-' + [guid]::NewGuid())
    New-Item -ItemType Directory -Force $tmp | Out-Null
    New-Item -ItemType Directory -Force $dir | Out-Null
    Pobierz $VDD_URL $VDD_SHA (Join-Path $tmp 'vdd.zip')
    Pobierz $NEF_URL $NEF_SHA (Join-Path $tmp 'nefcon.zip')
    Expand-Archive -Force (Join-Path $tmp 'vdd.zip') (Join-Path $tmp 'vdd')
    Expand-Archive -Force (Join-Path $tmp 'nefcon.zip') (Join-Path $dir 'nefcon')
    $inf = Get-ChildItem -Recurse -Filter MttVDD.inf (Join-Path $tmp 'vdd') | Select-Object -First 1
    if (-not $inf) { throw 'W paczce sterownika brak MttVDD.inf' }
    # ustawienia: rozdzielczosci pod tablet (1920x1200 poziomo i pionowo)
    [IO.File]::WriteAllText((Join-Path $dir 'vdd_settings.xml'), @'
__XML__
'@, (New-Object Text.UTF8Encoding $false))
    $kod = Nefcon @('install', ('"' + $inf.FullName + '"'), $hwid)
    Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
    # kod nefcon zapisujemy tylko do wgladu - apka sama sprawdza, czy monitor sie pojawil
    Zapisz ('OK zainstalowany (kod ' + $kod + ')')
} catch {
    Zapisz ('BLAD ' + $_.Exception.Message)
    exit 1
}
