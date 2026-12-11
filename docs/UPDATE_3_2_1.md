# Update the running bot from 3.2.0 to 3.2.1

[עברית](UPDATE_3_2_1_HE.md) · [Release](https://github.com/WizardLoop/shabbat/releases/tag/v3.2.1) · [Backup and rollback](BACKUP_RESTORE.md)

This maintenance release updates Composer to 2.11.4. It preserves the application schema, locked PHP packages, Telegram session and groups. No legacy import or Telegram command registration is required.

## Before starting

Use Bash as root on the Linux Docker host. The commands below assume the existing 3.2.0 service `shabbat` in `/root/shabat`, with project name `shabbat-production-310` and its named data and session volumes. A test instance must use its own existing directory, project, credentials and volumes. Allow space for a new image, a private backup of **both volumes**, and a verified SQLite copy. Choose a maintenance window away from a group closing or opening.

## Download, verify and upgrade

~~~bash
(
  set -eu
  umask 077
  assets=$(mktemp -d /root/shabbat-upload-3.2.1.XXXXXX)
  cd "$assets"
  url=https://github.com/WizardLoop/shabbat/releases/download/v3.2.1
  curl --fail --location --proto '=https' "$url/shabbat-3.2.1.zip" -o shabbat-3.2.1.zip
  curl --fail --location --proto '=https' "$url/SHA256SUMS" -o SHA256SUMS
  awk '$2 == "shabbat-3.2.1.zip" && NF == 2 && length($1) == 64 && $1 !~ /[^0-9a-f]/ { print; n++ } END { if (n != 1) exit 1 }' SHA256SUMS > deployment.sha256
  sha256sum -c deployment.sha256
  unzip -p shabbat-3.2.1.zip scripts/upgrade-compose-3.2.1.sh > upgrade.sh
  bash upgrade.sh /root/shabat shabbat-production-310 "$assets"
)
~~~

If uploading manually, put both release assets in the same private directory and run the verification and extraction lines there. Pass that directory’s absolute path as the third argument. The script verifies the live version and volumes, keeps the old image, copies `.env` into fresh source with the matching `SOURCE_URL`, then builds while the old service is still running. It stops the writer, saves both volumes together, checks patches, runtime and SQLite, preserves the old source, and starts the new container on the same volumes. Migration reports an empty migration list for a current 3.2.0 schema. Keep the private backup directory printed by the script.

## Confirm the update

After the first scheduler cycles, run these read-only checks on the host.

~~~bash
cd /root/shabat
docker compose -p shabbat-production-310 ps
docker compose -p shabbat-production-310 logs --tail=80 shabbat
docker compose -p shabbat-production-310 exec -T shabbat composer --no-ansi --version
docker compose -p shabbat-production-310 exec -T shabbat php bin/health.php --deep
~~~

Expect Composer 2.11.4, `healthy: true`, version `3.2.1` and a commit matching the release. An initial `starting` status is normal. Check `/source` in private. If a check keeps failing, inspect the logs before any further restart.

## If the upgrade stops

A failure before the stop leaves the old process running. If the old container was only stopped and the source has not moved, inspect its image and current state before starting that same container again. After a completed source swap, stop the new service and keep its current source and state before rolling back. The backup holds the previous `source/`, the rollback tag in `old-image.txt`, the original Compose image name in `compose-image.txt`, and the verified volume snapshot `state.tar.gz` with `state.sha256`. Restore the previous source to the original path, tag the preserved image with the original Compose image name, and use the same project and volumes with `up -d --no-build`. See [backup and rollback](BACKUP_RESTORE.md) before restoring data. A 3.2.0 to 3.2.1 update has no schema change. Restoring an older snapshot discards newer database state and cannot undo actions already accepted by Telegram. Keep a single writer and never run `down -v` during this update.
