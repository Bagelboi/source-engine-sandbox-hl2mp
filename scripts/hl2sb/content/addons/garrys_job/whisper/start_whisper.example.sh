#!/bin/sh
# Example: starts whisper.cpp's server for the "local" speech input of Garry's Job.
# Copy this file to start_whisper.sh and set the two paths to your own files.
# Nothing is downloaded: get whisper.cpp and a ggml model yourself.
WHISPER_SERVER="$HOME/whisper.cpp/build/bin/whisper-server"
WHISPER_MODEL="$HOME/whisper.cpp/models/ggml-base.en.bin"
exec "$WHISPER_SERVER" -m "$WHISPER_MODEL" --host 127.0.0.1 --port 8080
