@echo off
REM Cai dat toan bo CSDL FitLife Hub (dat file nay o thu muc goc repo). Vi du:
REM   CaiDat_TatCa.bat --dry-run
REM   CaiDat_TatCa.bat
REM   CaiDat_TatCa.bat --server "localhost\SQLEXPRESS"
REM   CaiDat_TatCa.bat --tao-lai --partition
REM   CaiDat_TatCa.bat --server localhost --user sa --password "MatKhau" --tao-lai
chcp 65001 >nul
cd /d "%~dp0"
set PYTHONUTF8=1
where python >nul 2>nul
if %errorlevel%==0 (python CaiDat_TatCa.py %*) else (py -3 CaiDat_TatCa.py %*)
pause