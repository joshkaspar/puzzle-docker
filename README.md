# puzzle-docker

A Docker image for [Puzzle](https://github.com/sidhant947/puzzle), a Flutter app with 300+
offline brain games. Upstream ships no Docker image and no web release, so this repo builds
the Flutter web target from source at a pinned commit and serves it with nginx (stable line,
Alpine).

The image is built from two sources, each pinned to a commit in the `Dockerfile`:

| Source | Pin | What it gives |
|---|---|---|
| [joshkaspar/Puzzle](https://github.com/joshkaspar/Puzzle), a mirror of upstream | `PUZZLE_REF`, a commit of its `main` | The Flutter app, at `/` |
| [joshkaspar/kaspar-puzzles](https://github.com/joshkaspar/kaspar-puzzles) | `GAMES_REF` | Two prebuilt daily games: Train Tracks at `/tracks/` and Rack & Resonance at `/rack/` |

The games stage only fetches the games repo's `site/` folder; nothing is built there.

Image: `ghcr.io/joshkaspar/puzzle-docker:<short fork commit>-g<short games commit>-n<nginx minor>`,
e.g. `9c35ad7-g5bf98d2-n1.30` (also `:latest`).

## The fork

[joshkaspar/Puzzle](https://github.com/joshkaspar/Puzzle) is a plain mirror of
[sidhant947/puzzle](https://github.com/sidhant947/puzzle): its `main` has no commits of its
own, and `PUZZLE_REF` pins a commit of it. It's kept for upstream PRs, and as a copy in case
upstream rewrites or deletes history. To take upstream's updates:

```sh
git fetch upstream
git checkout main && git merge --ff-only upstream/main && git push origin main
```

Review what came in, then bump `PUZZLE_REF` (see "Updating" below).

Until 2026-11-22 the games lived in the fork, on its `train-tracks` branch (`tools/` and
`web/tracks|rack`), and `PUZZLE_REF` pinned that branch. The branch is kept, so tags built
from it (`…-n1.30` without a `-g` part) stay reproducible, but it's no longer deployed.

## Run it

```sh
cp .env.example .env    # adjust port, bind address, etc.
docker compose up -d
```

Then open `http://<host>:8095` (or whatever `PUZZLE_PORT` you set). Train Tracks is at
`http://<host>:8095/tracks/` and Rack & Resonance at `http://<host>:8095/rack/`.

Settings in `.env`:

| Variable | Default | Meaning |
|---|---|---|
| `PUZZLE_TAG` | `9c35ad7-g5bf98d2-n1.30` | Image tag (short fork commit + short games commit + nginx minor) |
| `PUZZLE_PORT` | `8095` | Host port |
| `PUZZLE_BIND` | `0.0.0.0` | Host address to bind |
| `PUZZLE_CONTAINER_NAME` | `puzzle` | Container name |
| `PUZZLE_MEM_LIMIT` | `128m` | Memory limit |

There are no volumes. Game progress is stored in each browser (IndexedDB for the app,
localStorage for Train Tracks and Rack & Resonance), not on the server, so there is nothing to back up and
progress doesn't sync between devices.

The container runs read-only, with all capabilities dropped except the four nginx needs
(`CHOWN`, `SETUID`, `SETGID`, `NET_BIND_SERVICE`) and `no-new-privileges` set. It only serves
static files.

## Why CI builds the image

GitHub Actions (`.github/workflows/image.yml`) builds and pushes the image on every push to
`main`. The build stage uses `ghcr.io/cirruslabs/flutter:stable`, which is several GB because
it bundles the Android SDK. Building in CI means a host only pulls the final image (nginx plus
the web assets) and never has to store the Flutter image.

You can still build locally: `docker build -t puzzle .`

## Building the app without the extra games

The `app` target is the Puzzle app alone, with nothing from the games repo (BuildKit
skips the games stage). To build the original upstream app, with no fork code at all:

```sh
docker build --target app -t puzzle \
  --build-arg PUZZLE_REPO=https://github.com/sidhant947/puzzle.git \
  --build-arg PUZZLE_REF=main \
  https://github.com/joshkaspar/puzzle-docker.git
```

- `PUZZLE_REF` takes a branch, a tag or a full commit hash.
- The build pulls the multi-GB Flutter image, so it needs that much free disk.
- To run it, set `image: puzzle` (your local tag) in `docker-compose.yml`.

CI only publishes the full image. If an app-only image is ever wanted, a second
build-push step with `target: app` and a `-app` tag suffix would cover it.

## Updating

Updates are deliberate, never automatic. The compose file pins an exact tag rather than
`:latest`, so a CI run never changes what a host runs. Each tag names one fork commit, one
games commit and one nginx minor, so old tags stay available for rollback.

What gets updated, and how:

| Component | Where | How it's kept current |
|---|---|---|
| Puzzle | `PUZZLE_REF` in the `Dockerfile` | By hand: merge upstream into the fork after reviewing it, then bump |
| Games | `GAMES_REF` in the `Dockerfile` | By hand: after a game change is pushed to kaspar-puzzles and its CI passes |
| alpine/git (games stage) | `FROM alpine/git:<version>` in the `Dockerfile` | Dependabot PR (weekly) |
| nginx | `FROM nginx:<minor>-alpine` in the `Dockerfile` | Dependabot PR (weekly). Stable line only: odd minors (mainline) are ignored |
| GitHub Actions | `.github/workflows/image.yml` | Dependabot PR (weekly) |
| Flutter | `FLUTTER_IMAGE` build arg | Floats on `stable`, like upstream (see below) |

Patch releases within an nginx minor (e.g. 1.30.0 → 1.30.1) arrive when the image is rebuilt.
To pick one up without other changes, run the workflow manually (Actions → image → Run
workflow); it overwrites the current tag with the same contents on a newer base.

To release a change:

1. Edit the `Dockerfile`: a new `GAMES_REF` for a game change, a new `PUZZLE_REF` for an
   app change, or merge the Dependabot PR for nginx.
2. Change the default tag here (above), in `docker-compose.yml` and in `.env.example` to
   match: `<first 7 of PUZZLE_REF>-g<first 7 of GAMES_REF>-n<nginx minor>`.
3. Push to `main` and wait for the workflow to finish. The build is cached, so when only
   `GAMES_REF` changed it takes about a minute.
4. On the host, set `PUZZLE_TAG` in `.env`, then `docker compose pull && docker compose up -d`.
   To roll back, set the previous tag and do the same.

The games are copied over the app's files. If upstream ever adds its own `/tracks/` or
`/rack/`, the games would silently replace them, so check for that when bumping
`PUZZLE_REF`.

Upstream CI builds on Flutter's `stable` channel with no pinned version, and so does this
repo. If a future stable release breaks the build, pin one with
`--build-arg FLUTTER_IMAGE=ghcr.io/cirruslabs/flutter:<version>`.

## License

Puzzle is © its authors and licensed under GPL-3.0. The image contains a build of it, and its
corresponding source is the fork commit named by `PUZZLE_REF` plus the files in this repo.
The games are also GPL-3.0; their source is the kaspar-puzzles commit named by `GAMES_REF`.
The packaging in this repo is also licensed under GPL-3.0 (see `LICENSE`).
