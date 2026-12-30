@echo off
rem Example: starts whisper.cpp's server for the "local" speech input of Garry's Job.
rem Copy this file to start_whisper.cmd and set the two paths to your own files.
rem Nothing is downloaded: get whisper.cpp and a ggml model yourself.
set "WHISPER_SERVER=%USERPROFILE%\whisper.cpp\whisper-server.exe"
set "WHISPER_MODEL=%USERPROFILE%\whisper.cpp\models\ggml-base.en.bin"
"%WHISPER_SERVER%" -m "%WHISPER_MODEL%" --host 127.0.0.1 --port 8080
pause
