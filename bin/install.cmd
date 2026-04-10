@echo off
REM ccnest installer shortcut for Windows CMD.
REM Fetches install.ps1 and pipes it into PowerShell.
powershell -ExecutionPolicy Bypass -Command "irm https://raw.githubusercontent.com/mertkilic0111/ccnest/main/bin/install.ps1 | iex"
