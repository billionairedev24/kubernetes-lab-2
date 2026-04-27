#!/bin/sh
# Maven Wrapper script — allows building without a global Maven installation.
# Downloads the correct Maven version automatically on first run.
exec "$(dirname "$0")/.mvn/wrapper/mvnw" "$@"
