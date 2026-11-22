# Puzzle — Flutter web build served by nginx, plus two daily browser games.
# The app is built from joshkaspar/Puzzle (a mirror of sidhant947/puzzle) at
# PUZZLE_REF, a commit of its main. Upstream ships no web release or image.
# The games, Train Tracks (/tracks/) and Rack & Resonance (/rack/), are prebuilt
# pages copied from joshkaspar/kaspar-puzzles at GAMES_REF. Bump both refs
# deliberately.
# The nginx base tracks the stable line (even minor: 1.30, 1.32, ...).
#
# Targets: the default (last) stage is the app plus the games. `--target app`
# builds the app alone and never fetches the games repo.

ARG FLUTTER_IMAGE=ghcr.io/cirruslabs/flutter:stable

FROM ${FLUTTER_IMAGE} AS build
ARG PUZZLE_REPO=https://github.com/joshkaspar/Puzzle.git
ARG PUZZLE_REF=9c35ad727892583e741faccf1c6f8d67bcb9804e
WORKDIR /src
RUN git init -q . \
 && git remote add origin "$PUZZLE_REPO" \
 && git fetch -q --depth 1 origin "$PUZZLE_REF" \
 && git checkout -q FETCH_HEAD
RUN flutter config --no-analytics --enable-web \
 && flutter pub get \
 && flutter build web --release --base-href /

# Fetches the games' prebuilt pages (site/); builds nothing.
FROM alpine/git:2.54.1 AS games
ARG GAMES_REPO=https://github.com/joshkaspar/kaspar-puzzles.git
ARG GAMES_REF=5bf98d27685943eb0a0624c5f659f8c3e39f3a31
WORKDIR /src
RUN git init -q . \
 && git remote add origin "$GAMES_REPO" \
 && git fetch -q --depth 1 origin "$GAMES_REF" \
 && git checkout -q FETCH_HEAD \
 && test -f site/tracks/index.html && test -f site/rack/index.html

FROM nginx:1.30-alpine AS app
LABEL org.opencontainers.image.source="https://github.com/joshkaspar/puzzle-docker" \
      org.opencontainers.image.licenses="GPL-3.0-only" \
      org.opencontainers.image.title="puzzle" \
      org.opencontainers.image.description="Puzzle (sidhant947/puzzle, via the mirror joshkaspar/Puzzle) Flutter web build served by nginx"
COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=build /src/build/web /usr/share/nginx/html
EXPOSE 80
HEALTHCHECK --interval=60s --timeout=5s CMD wget -qO- http://127.0.0.1/ >/dev/null || exit 1

# Default target: the app plus the games. They're copied last, so they win over
# any same-named files from the app build (see the README if upstream ever adds
# its own /tracks/ or /rack/).
FROM app
LABEL org.opencontainers.image.description="Puzzle (sidhant947/puzzle, via the mirror joshkaspar/Puzzle) Flutter web build served by nginx, plus Train Tracks and Rack & Resonance (joshkaspar/kaspar-puzzles)"
COPY --from=games /src/site/ /usr/share/nginx/html/
