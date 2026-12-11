#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-only
# Exercise the production upgrade helper with fake Docker and disposable files.
set -euo pipefail
helper=$(cd "$(dirname "$0")/../scripts" && pwd)/upgrade-compose-3.2.1.sh
ROOT=$(mktemp -d)
export ROOT REAL_MKTEMP
REAL_MKTEMP=$(command -v mktemp)
trap 'rm -rf -- "$ROOT"' EXIT
mkdir "$ROOT/mock"
printf '#!/bin/sh\necho 0\n' > "$ROOT/mock/id"
cat > "$ROOT/mock/mktemp" <<'MOCK'
#!/usr/bin/env bash
set -eu
if [[ $2 == /root/shabat-backup-3.2.1.XXXXXX ]]; then
  exec "$REAL_MKTEMP" -d "$CASE/shabat-backup-3.2.1.XXXXXX"
fi
exec "$REAL_MKTEMP" "$@"
MOCK
cat > "$ROOT/mock/docker" <<'MOCK'
#!/usr/bin/env bash
set -eu
case "$1" in
  inspect)
    case "$3" in
      '{{.Id}}') echo container123 ;;
      '{{.Image}}') echo sha256:abc ;;
      '{{.Config.Image}}') echo existing-shabbat ;;
      '{{.State.Running}}') if [[ -f $CASE/stopped ]]; then echo false; else echo true; fi ;;
      *'/app/data'*) if [[ $scenario == wrong_volume ]]; then echo other-project; else echo existing_bot-data; fi ;;
      *'/app/runtime'*) echo existing_madeline-session ;;
      *) exit 9 ;;
    esac ;;
  ps) if [[ ! -f $CASE/stopped ]]; then echo container123; fi ;;
  image) echo image-tag >> "$CASE/operations" ;;
  compose)
    shift
    [[ $1 == --project-name && $2 == existing && $3 == --project-directory && $5 == --file ]]
    shift 6
    echo "$1" >> "$CASE/operations"
    case "$1" in
      ps) if [[ ${2:-} == -q ]]; then echo container123; fi ;;
      config|exec|build) ;;
      stop) touch "$CASE/stopped" ;;
      run)
        [[ -f $CASE/stopped && $* == *'--interactive=false -T'* ]]
        for value in "$@"; do
          if [[ $value == *:/backup ]]; then
            [[ $scenario != backup_failure ]] || exit 31
            tar -czf "${value%:/backup}/state.tar.gz" -C "$CASE/state" data runtime
          fi
        done ;;
      up) [[ $* == *'--no-build --force-recreate shabbat'* && -f $CASE/stopped ]] ;;
      *) exit 9 ;;
    esac ;;
  *) exit 9 ;;
esac
MOCK
chmod +x "$ROOT/mock/"*
export PATH="$ROOT/mock:$PATH"
for scenario in success wrong_volume wrong_checksum backup_failure; do
  CASE=$ROOT/$scenario; export CASE scenario
  mkdir -p "$CASE/current" "$CASE/assets" "$CASE/state/data" "$CASE/state/runtime/bot.shabbat"
  printf '3.2.0\n' > "$CASE/current/VERSION"
  touch "$CASE/current/docker-compose.yml" "$CASE/operations"
  printf 'DUMMY=preserved\nBUILD_COMMIT=old\nSOURCE_URL=old\n' > "$CASE/current/.env"
  printf 'fixture\n' > "$CASE/state/data/shabbat.sqlite"
  printf 'fixture\n' > "$CASE/state/runtime/bot.shabbat/safe.php"
  (cd "$CASE/assets" && "${PYTHON:-python3}" - <<'PY'
from hashlib import sha256
from pathlib import Path
from zipfile import ZipFile
with ZipFile("shabbat-3.2.1.zip", "w") as z:
    z.writestr("VERSION", "3.2.1\n")
    z.writestr("build-info.json", "{}")
    z.writestr("docker-compose.yml", "")
asset = Path("shabbat-3.2.1.zip")
Path("SHA256SUMS").write_bytes(f"{sha256(asset.read_bytes()).hexdigest()}  {asset.name}\n".encode())
PY
  )
  if [[ $scenario == wrong_checksum ]]; then printf 'x' >> "$CASE/assets/shabbat-3.2.1.zip"; fi
  if bash "$helper" "$CASE/current" existing "$CASE/assets" > "$CASE/log" 2>&1; then
    [[ $scenario == success ]] || { cat "$CASE/log"; exit 1; }
    backup=$(printf '%s' "$CASE"/shabat-backup-3.2.1.??????)
    [[ $(cat "$backup/source/VERSION") == 3.2.0 && $(cat "$CASE/current/VERSION") == 3.2.1 ]]
    grep -Fxq 'SOURCE_URL=https://github.com/WizardLoop/shabbat/releases/tag/v3.2.1' "$CASE/current/.env"
    grep -Fxq DUMMY=preserved "$CASE/current/.env"
    ! grep -q '^BUILD_COMMIT=' "$CASE/current/.env" || exit 1
    [[ $(cat "$backup/compose-image.txt") == existing-shabbat && -s $backup/old-image.txt ]]
    (cd "$backup" && sha256sum -c state.sha256)
    [[ $(tar -xOzf "$backup/state.tar.gz" data/shabbat.sqlite) == fixture ]]
    [[ $(tar -xOzf "$backup/state.tar.gz" runtime/bot.shabbat/safe.php) == fixture ]]
    [[ $(paste -sd' ' "$CASE/operations") == 'ps exec image-tag config build stop run run up ps' ]]
  else
    [[ $scenario != success ]] || { cat "$CASE/log"; exit 1; }
    ! grep -Fxq up "$CASE/operations" || exit 1
    [[ $(cat "$CASE/current/VERSION") == 3.2.0 ]]
    if [[ $scenario != backup_failure ]]; then
      ! grep -Fxq stop "$CASE/operations" || exit 1
    else
      grep -Fxq stop "$CASE/operations"
    fi
  fi
done
echo '3.2.1 upgrade harness passed (four offline scenarios).'
