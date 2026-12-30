@echo off
REM Run ONCE as Administrator: lets phones / other PCs reach Django on port 8000
netsh advfirewall firewall add rule name="Django 8000" dir=in action=allow protocol=TCP localport=8000
pause
