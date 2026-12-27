#!/bin/bash
# Draws the turning headphones into Sources/Art.
set -e; cd "$(dirname "$0")/../.."; T=$(mktemp -d); swiftc -O -o "$T/ears" Sources/Ears/shapes.swift Sources/Ears/main.swift; "$T/ears" Sources/Art; rm -rf "$T"
