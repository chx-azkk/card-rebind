package com.cardrebind.card_rebind

import android.app.AlarmManager
import android.app.PendingIntent
import android.app.Service
import android.content.pm.ServiceInfo
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.IBinder
import android.os.SystemClock
import android.util.Log
import androidx.core.app.ServiceCompat
import androidx.work.ExistingWorkPolicy
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.WorkManager
import java.util.concurrent.TimeUnit
import androidx.core.content.ContextCompat

class KeepAliveForegroundService : Service() {
    companion object {
        private const val TAG = "KeepAliveForegroundService"
        private const val RESTART_WORK_NAME = "keepalive_restart_work"
        private const val RESTART_REQUEST_CODE = 1001
        private const val RESTART_DELAY_MS = 6000L

        fun start(context: Context) {
            val intent = Intent(context, KeepAliveForegroundService::class.java)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                ContextCompat.startForegroundService(context, intent)
            } else {
                context.startService(intent)
            }
        }
    }

    override fun onCreate() {
        super.onCreate()
        NotificationHelper.createNotificationChannel(this)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val notification = NotificationHelper.getForegroundNotification(this)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            ServiceCompat.startForeground(
                this,
                NotificationHelper.FOREGROUND_NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE
            )
        } else {
            startForeground(
                NotificationHelper.FOREGROUND_NOTIFICATION_ID,
                notification
            )
        }
        cancelScheduledRestart()
        Log.d(TAG, "Foreground service started and restart callbacks cleared")
        return START_STICKY
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        Log.d(TAG, "Task removed, scheduling delayed restart")
        scheduleRestart()
        super.onTaskRemoved(rootIntent)
    }

    override fun onDestroy() {
        Log.d(TAG, "Service destroyed, scheduling delayed restart")
        scheduleRestart()
        super.onDestroy()
    }

    private fun scheduleRestart() {
        val alarmManager = getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
        val restartIntent = Intent(this, RestartKeepAliveReceiver::class.java).apply {
            component = ComponentName(this@KeepAliveForegroundService, RestartKeepAliveReceiver::class.java)
        }
        val pendingIntent = PendingIntent.getBroadcast(
            this,
            RESTART_REQUEST_CODE,
            restartIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val triggerAtMillis = SystemClock.elapsedRealtime() + RESTART_DELAY_MS

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            alarmManager.setExactAndAllowWhileIdle(
                AlarmManager.ELAPSED_REALTIME_WAKEUP,
                triggerAtMillis,
                pendingIntent
            )
        } else {
            alarmManager.setExact(
                AlarmManager.ELAPSED_REALTIME_WAKEUP,
                triggerAtMillis,
                pendingIntent
            )
        }

        val restartWork = OneTimeWorkRequestBuilder<KeepAliveRestartWorker>()
            .setInitialDelay(8, TimeUnit.SECONDS)
            .build()
        WorkManager.getInstance(applicationContext).enqueueUniqueWork(
            RESTART_WORK_NAME,
            ExistingWorkPolicy.REPLACE,
            restartWork
        )
        Log.d(TAG, "Restart scheduled via AlarmManager and WorkManager")
    }

    private fun cancelScheduledRestart() {
        val alarmManager = getSystemService(Context.ALARM_SERVICE) as? AlarmManager
        val restartIntent = Intent(this, RestartKeepAliveReceiver::class.java).apply {
            component = ComponentName(this@KeepAliveForegroundService, RestartKeepAliveReceiver::class.java)
        }
        val pendingIntent = PendingIntent.getBroadcast(
            this,
            RESTART_REQUEST_CODE,
            restartIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        alarmManager?.cancel(pendingIntent)
        pendingIntent.cancel()
        WorkManager.getInstance(applicationContext).cancelUniqueWork(RESTART_WORK_NAME)
    }

    override fun onBind(intent: Intent?): IBinder? = null
}
