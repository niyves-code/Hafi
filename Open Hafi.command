#!/bin/zsh
set -eu
cd "${0:A:h}/Native"
./iphone.command
./android.command
