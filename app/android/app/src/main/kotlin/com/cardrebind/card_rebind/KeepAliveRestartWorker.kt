package com.cardrebind.card_rebind

import android.content.Context
import androidx.work.CoroutineWorker
import androidx.work.WorkerParameters

class KeepAliveRestartWorker(
    appContext: Context,
    params: WorkerParameters
) : CoroutineWorker(appContext, params) {

    override suspend fun doWork(): Result {
        KeepAliveForegroundService.start(applicationContext)
        return Result.success()
    }
}
