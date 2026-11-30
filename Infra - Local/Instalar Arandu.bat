@echo off
rem Abre o painel do Arandu Digital: instala na primeira vez, depois liga,
rem desliga, faz backup etc. A janela preta fecha sozinha.
chcp 65001 >nul
start "" powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File "%~dp0scripts\arandu.ps1"
