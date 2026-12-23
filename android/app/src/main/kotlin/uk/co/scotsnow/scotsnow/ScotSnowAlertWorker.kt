package uk.co.scotsnow.scotsnow

import android.content.Context
import androidx.work.Worker
import androidx.work.WorkerParameters

class ScotSnowAlertWorker(
    appContext: Context,
    workerParams: WorkerParameters
) : Worker(appContext, workerParams) {

    override fun doWork(): Result {
        ScotSnowAlertReceiver.runAlertChecks(applicationContext)
        return Result.success()
    }
}
