# Shabbat 3.2.1

This maintenance release updates Composer to 2.11.4 for Docker builds, CI and release packaging. Composer's [9 December security release](https://getcomposer.org/changelog/2.11.4) fixes handling of untrusted projects and package sources. The Telegram bot does not run Composer while processing messages.

The PHP production image stays on 8.4.28. The Composer lock, MadelineProto 8.23.1, both local patches and SQLite migrations 001–017 are unchanged from 3.2.0. Group settings, command menus and scheduled messages keep their existing behavior.

## Updating a 3.2.0 installation

Use the [English guide](UPDATE_3_2_1.md) or the [Hebrew guide](UPDATE_3_2_1_HE.md). Keep the existing Compose project, data and session volumes. No legacy group import or menu refresh is needed for this patch. Retain the verified backups and check the reported version and health after startup.

The release provides `shabbat-3.2.1.zip`, `shabbat-3.2.1-corresponding-source.zip`, `RELEASE_MANIFEST.json` and `SHA256SUMS`. Verify the deployment ZIP before using it. The manifest identifies the source commit used for packaging. See [backup and restore](BACKUP_RESTORE.md), [source scope](LICENSING.md) and the [changelog](../CHANGELOG.md).
