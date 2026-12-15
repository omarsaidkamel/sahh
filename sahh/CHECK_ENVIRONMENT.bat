@echo off
setlocal
cd /d "%~dp0"
title Sahh - Environment Check

echo ==============================================================
echo Sahh - Windows Environment Check
echo ==============================================================
echo.
flutter --version
echo.
flutter doctor -v
echo.
echo Required for Windows builds: Flutter + Visual Studio Desktop C++.
pause
