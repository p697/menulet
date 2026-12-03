package com.ziweiliu.xiaojiudan.data

/** Matches iOS deleteEverything: preferences survive; all default-menu deletions remain durable. */
internal fun clearedUserData(previous: AppState): AppState = AppState(
    settings = previous.settings,
    deletedDefaultMenuIDs = BackupValidation.defaultMenuIDs.sorted(),
)
