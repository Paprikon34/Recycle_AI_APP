@echo off
rem Recycle AI - spusteni na Windows dvojklikem.
rem Poprve vse potrebne nainstaluje (10-20 minut), pristi start je hned.
rem Okno nech otevrene, dokud appku pouzivas. Zavrenim okna se appka vypne.
setlocal
title Recycle AI
cd /d "%~dp0server"
set "PORT=8000"
set "URL=http://localhost:%PORT%/"

echo.
echo  Recycle AI
echo  ==========
echo.

rem Uz bezi? Jen otevri prohlizec.
curl -s -o nul "http://localhost:%PORT%/api/v1/health" && (
  echo Appka uz bezi, oteviram prohlizec.
  start "" "%URL%"
  exit /b 0
)

rem 1) Python
set "PY="
py -3 --version >nul 2>&1 && set "PY=py -3"
if not defined PY (
  python --version >nul 2>&1 && set "PY=python"
)
if not defined PY (
  echo Chybi Python. Zkousim ho nainstalovat automaticky...
  echo Pokud se objevi dotaz "Chcete povolit...", klikni na ANO.
  echo.
  winget install -e --id Python.Python.3.12 --accept-source-agreements --accept-package-agreements
  if errorlevel 1 (
    echo.
    echo Automaticka instalace se nepovedla. Nainstaluj Python rucne:
    echo   1. Otevri https://www.python.org/downloads/windows/
    echo   2. Stahni "Windows installer 64-bit" verze 3.12
    echo   3. V instalaci DOLE ZASKRTNI "Add python.exe to PATH" a klikni Install Now
    echo Potom tento soubor spust znovu.
  ) else (
    echo.
    echo Python je nainstalovany. ZAVRI toto okno a spust soubor znovu.
  )
  echo.
  pause
  exit /b 0
)

rem 2) Knihovny pro AI (jen poprve)
if not exist ".venv\.nainstalovano" (
  echo Prvni spusteni: instaluji knihovny pro AI.
  echo Trva to 10-20 minut a stahuje se asi 1 GB. Okno nezavirej.
  echo.
  %PY% -m venv .venv || goto :fail
  ".venv\Scripts\python.exe" -m pip install --upgrade pip || goto :fail
  ".venv\Scripts\python.exe" -m pip install -r requirements.txt || goto :fail
  echo ok> ".venv\.nainstalovano"
  echo.
  echo Instalace hotova.
)

rem 3) Az server nabehne, otevri prohlizec (na pozadi)
start "" /min powershell -NoProfile -WindowStyle Hidden -Command "for($i=0;$i -lt 180;$i++){try{Invoke-WebRequest -UseBasicParsing -TimeoutSec 2 'http://localhost:%PORT%/api/v1/health' | Out-Null; Start-Process '%URL%'; break}catch{Start-Sleep 1}}"

echo.
echo Spoustim appku... za chvili se otevre v prohlizeci (%URL%).
echo Toto okno nech otevrene. Appku vypnes zavrenim okna.
echo.
set "PYTHONWARNINGS=ignore"
".venv\Scripts\python.exe" -m uvicorn app.main:app --host 0.0.0.0 --port %PORT% --log-level warning || goto :fail
exit /b 0

:fail
echo.
echo CHYBA: neco se nepovedlo. Jsi pripojeny k internetu?
echo Zkopiruj text vyse a posli ho tymu.
echo.
pause
exit /b 1
