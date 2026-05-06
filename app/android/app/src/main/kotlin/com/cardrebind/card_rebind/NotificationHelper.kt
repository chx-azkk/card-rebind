package com.cardrebind.card_rebind

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat

object NotificationHelper {
    private const val CHANNEL_ID = "cardrebind_sms_channel"
    private const val CHANNEL_NAME = "绑定短信提醒"
    private const val CHANNEL_DESCRIPTION = "收到绑定验证码短信时发送提醒"
    private const val WORK_CHANNEL_ID = "cardrebind_work_channel"
    private const val WORK_CHANNEL_NAME = "CardRebind 后台处理"
    private const val WORK_CHANNEL_DESCRIPTION = "后台短信识别与保活服务"
    private const val NOTIFICATION_ID_BASE = 1000

    internal const val FOREGROUND_NOTIFICATION_ID = 9999

    fun createNotificationChannel(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return

        val manager =
            context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

        val messageChannel = NotificationChannel(
            CHANNEL_ID,
            CHANNEL_NAME,
            NotificationManager.IMPORTANCE_HIGH
        ).apply {
            description = CHANNEL_DESCRIPTION
            enableVibration(true)
            enableLights(true)
            setShowBadge(true)
        }

        val workChannel = NotificationChannel(
            WORK_CHANNEL_ID,
            WORK_CHANNEL_NAME,
            NotificationManager.IMPORTANCE_LOW
        ).apply {
            description = WORK_CHANNEL_DESCRIPTION
            setShowBadge(false)
        }

        manager.createNotificationChannel(messageChannel)
        manager.createNotificationChannel(workChannel)
    }

    fun sendSmsNotification(
        context: Context,
        platformName: String,
        smsPreview: String,
        simSlot: Int = -1,
        notificationId: Int = NOTIFICATION_ID_BASE + (System.currentTimeMillis() % 1000).toInt()
    ) {
        val pendingIntent = buildLaunchPendingIntent(
            context = context,
            requestCode = notificationId,
            platformName = platformName
        )

        val simLabel = if (simSlot >= 0) "（SIM${simSlot + 1}）" else ""
        val notification = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(android.R.drawable.ic_dialog_info)
            .setContentTitle("检测到新绑定$simLabel：$platformName")
            .setContentText(smsPreview)
            .setStyle(NotificationCompat.BigTextStyle().bigText(smsPreview))
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setAutoCancel(true)
            .setContentIntent(pendingIntent)
            .addAction(
                android.R.drawable.ic_menu_view,
                "查看详情",
                pendingIntent
            )
            .build()

        val manager =
            context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        manager.notify(notificationId, notification)
    }

    fun getForegroundNotification(context: Context): Notification {
        val pendingIntent = buildLaunchPendingIntent(
            context = context,
            requestCode = FOREGROUND_NOTIFICATION_ID
        )

        return NotificationCompat.Builder(context, WORK_CHANNEL_ID)
            .setSmallIcon(android.R.drawable.ic_dialog_info)
            .setContentTitle("CardRebind 后台监听中")
            .setContentText("正在监听短信中的绑定信息")
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setContentIntent(pendingIntent)
            .build()
    }

    private fun buildLaunchPendingIntent(
        context: Context,
        requestCode: Int,
        platformName: String? = null
    ): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                Intent.FLAG_ACTIVITY_SINGLE_TOP or
                Intent.FLAG_ACTIVITY_CLEAR_TOP
            if (!platformName.isNullOrEmpty()) {
                putExtra("platform_name", platformName)
            }
        }

        return PendingIntent.getActivity(
            context,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }
}
