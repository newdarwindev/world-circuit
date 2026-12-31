#!/bin/sh
# Explicit opt-in only. Play.command remains microphone-free.
set -eu
umask 077
here=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
exec python3 -B "$here/voice_session.py" "$@"
