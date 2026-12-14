@echo off
setlocal
where py >nul 2>nul
if errorlevel 1 goto python
py -3 "%~dp0Runner\run_tests.py" developer_test_support %*
exit /b %errorlevel%
:python
python "%~dp0Runner\run_tests.py" developer_test_support %*
exit /b %errorlevel%
