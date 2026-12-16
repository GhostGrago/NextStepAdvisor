@echo off
cd /d "%~dp0"
python -X utf8 review.py --open --watch
if errorlevel 1 pause
