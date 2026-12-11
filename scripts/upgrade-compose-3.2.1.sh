#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-only
# Run on the Linux host where the 3.2.0 Compose project is already running.
set -euo pipefail
umask 077

die() { printf '%s\n' "$*" >&2; exit 1; }
[[ $(id -u) == 0 ]] || die 'Run as root on the Docker host.'
CURRENT=$(realpath -e "${1:-/root/shabat}")
PROJECT=${2:-shabbat-production-310}
ASSETS=$(realpath -e "${3:?Pass the directory containing the deployment ZIP and SHA256SUMS}")
[[ $CURRENT != / && -d $ASSETS && -f $CURRENT/.env && -f $CURRENT/docker-compose.yml ]] || die 'Check source directory and private configuration.'
[[ $(cat "$CURRENT/VERSION") == 3.2.0 ]] || die 'Expected an existing 3.2.0 deployment.'
SOURCE=$CURRENT
cd /
unset BUILD_COMMIT
compose() {
  docker compose --project-name "$PROJECT" --project-directory "$SOURCE" \
    --file "$SOURCE/docker-compose.yml" "$@" </dev/null
}
CID=$(compose ps -q shabbat)
[[ -n $CID && $(docker inspect -f '{{.State.Running}}' "$CID") == true ]] || die 'Expected one running shabbat container.'
for pair in '/app/data:bot-data' '/app/runtime:madeline-session'; do
  dest=${pair%:*}
  volume=${PROJECT}_${pair#*:}
  mounted=$(docker inspect -f "{{range .Mounts}}{{if eq .Destination \"$dest\"}}{{.Name}}{{end}}{{end}}" "$CID")
  [[ $mounted == "$volume" ]] || die "Unexpected volume at $dest. No changes made."
  users=$(docker ps -q --no-trunc --filter "volume=$volume")
  [[ $users == "$(docker inspect -f '{{.Id}}' "$CID")" ]] || die "Volume $volume must have exactly one running container."
done
compose exec -T shabbat sh -ec 'test "$(cat /app/VERSION)" = 3.2.0'
IMAGE_REF=$(docker inspect -f '{{.Config.Image}}' "$CID")
IMAGE_ID=$(docker inspect -f '{{.Image}}' "$CID")

BACKUP=$(mktemp -d "/root/shabat-backup-3.2.1.XXXXXX")
STAGE=$(mktemp -d "$(dirname "$CURRENT")/shabat-release-3.2.1.XXXXXX")
printf 'Backup: %s\nStaged source: %s\n' "$BACKUP" "$STAGE"
(
  cd "$ASSETS"
  awk '$2 == "shabbat-3.2.1.zip" && NF == 2 && length($1) == 64 && $1 !~ /[^0-9a-f]/ { print; n++ } END { if (n != 1) exit 1 }' SHA256SUMS > "$BACKUP/deployment.sha256"
  sha256sum -c "$BACKUP/deployment.sha256"
)
unzip -q "$ASSETS/shabbat-3.2.1.zip" -d "$STAGE"
[[ $(cat "$STAGE/VERSION") == 3.2.1 && -f $STAGE/build-info.json ]] || die 'Release identity is missing.'
awk '!/^[[:space:]]*(export[[:space:]]+)?(SOURCE_URL|BUILD_COMMIT)[[:space:]]*=/' "$CURRENT/.env" > "$STAGE/.env"
printf '\nSOURCE_URL=https://github.com/WizardLoop/shabbat/releases/tag/v3.2.1\n' >> "$STAGE/.env"
chmod 600 "$STAGE/.env"
ROLLBACK_IMAGE="shabbat-rollback:pre-321-$(basename "$BACKUP" | tr '[:upper:]' '[:lower:]')"
docker image tag "$IMAGE_ID" "$ROLLBACK_IMAGE"
printf '%s\n' "$ROLLBACK_IMAGE" > "$BACKUP/old-image.txt"
printf '%s\n' "$IMAGE_REF" > "$BACKUP/compose-image.txt"

SOURCE=$STAGE
compose config --quiet
compose build shabbat
SOURCE=$CURRENT
printf 'Stopping shabbat for a consistent backup. Recovery files: %s\n' "$BACKUP"
compose stop shabbat
[[ $(docker inspect -f '{{.State.Running}}' "$CID") == false ]] || die 'Old container still running.'
for volume in "${PROJECT}_bot-data" "${PROJECT}_madeline-session"; do
  [[ -z $(docker ps -q --filter "volume=$volume") ]] || die "Volume $volume is still in use."
done

SOURCE=$STAGE
compose run --rm --no-deps --interactive=false -T --user 0:0 \
  --volume "$BACKUP:/backup" shabbat sh -ec '
    umask 077
    test -s /app/data/shabbat.sqlite
    test -s /app/runtime/bot.shabbat/safe.php
    tar -czf /backup/state.tar.gz -C /app data runtime
  '
tar -tzf "$BACKUP/state.tar.gz" >/dev/null
(cd "$BACKUP" && sha256sum state.tar.gz > state.sha256)
compose run --rm --no-deps --interactive=false -T shabbat sh -ec '
  php scripts/verify-patches.php
  php bin/self-check.php --release
  php bin/igbinary-check.php
  php bin/runtime-permissions.php --require-non-root
  mkdir -p /app/data/backups
  php bin/migrate.php --writers-stopped --db /app/data/shabbat.sqlite --backup-dir /app/data/backups
'
mv "$CURRENT" "$BACKUP/source"
mv "$STAGE" "$CURRENT"
SOURCE=$CURRENT
compose up -d --no-build --force-recreate shabbat
compose ps
printf '\n3.2.1 startup requested. Check deep health after the scheduler starts.\nBackup: %s\n' "$BACKUP"
