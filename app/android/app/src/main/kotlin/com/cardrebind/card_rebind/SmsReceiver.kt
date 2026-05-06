package com.cardrebind.card_rebind

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import androidx.work.*
import android.telephony.SmsMessage
import android.util.Log

class SmsReceiver : BroadcastReceiver() {
    companion object {
        const val TAG = "SmsReceiver"
        const val INPUT_SMS_BODY = "sms_body"
        const val INPUT_SMS_SENDER = "sms_sender"
        const val INPUT_SMS_DATE = "sms_date"
        const val INPUT_SMS_SUBSCRIPTION_ID = "sms_subscription_id"
        const val INPUT_SMS_SIM_SLOT = "sms_sim_slot"
    }

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == "android.provider.Telephony.SMS_RECEIVED") {
            val bundle = intent.extras ?: return
            val pdus = bundle.get("pdus") as? Array<*> ?: return
            val format = bundle.getString("format")
            if (pdus.isEmpty()) return

            val messages = pdus.mapNotNull { pdu ->
                runCatching {
                    SmsMessage.createFromPdu(pdu as ByteArray, format)
                }.getOrNull()
            }
            if (messages.isEmpty()) return

            val sender = messages.firstOrNull()?.displayOriginatingAddress ?: ""
            val body = messages.joinToString(separator = "") { it.messageBody ?: "" }
            val timestamp = messages.firstOrNull()?.timestampMillis ?: System.currentTimeMillis()
            val subscriptionId = resolveSubscriptionId(intent)
            val simSlot = resolveSimSlot(intent)
            val simInfo = SimInfoResolver.resolve(context, subscriptionId, simSlot)

            Log.d(
                TAG,
                "SMS received from: $sender, subId=${simInfo.subscriptionId}, simSlot=${simInfo.simSlot}, body=${body.take(40)}"
            )

            // ===== 核心改造：用 WorkManager 提交后台任务 =====
            // 即使 App 被杀，WorkManager 也会保证执行
            submitSmsProcessingTask(
                context,
                sender,
                body,
                timestamp,
                simInfo.subscriptionId,
                simInfo.simSlot
            )

            // 同时保留本地广播，供前台 Flutter 层实时展示用
            try {
                val broadcastIntent = Intent("com.cardrebind.SMS_RECEIVED")
                broadcastIntent.putExtra("address", sender)
                broadcastIntent.putExtra("body", body)
                broadcastIntent.putExtra("date", timestamp)
                broadcastIntent.putExtra("subscription_id", simInfo.subscriptionId)
                broadcastIntent.putExtra("sim_slot", simInfo.simSlot)
                broadcastIntent.putExtra("phone_number", simInfo.phoneNumber)
                context.sendBroadcast(broadcastIntent)
            } catch (_: Exception) {
                // 前台广播失败不影响后台处理
            }
        }
    }

    /**
     * 提交短信处理到 WorkManager 后台队列
     * 使用 OneTimeWorkRequest 保证每条短信只执行一次
     */
    private fun submitSmsProcessingTask(
        context: Context,
        sender: String,
        body: String,
        timestamp: Long,
        subscriptionId: Int,
        simSlot: Int
    ) {
        val inputData = workDataOf(
            INPUT_SMS_SENDER to sender,
            INPUT_SMS_BODY to body,
            INPUT_SMS_DATE to timestamp,
            INPUT_SMS_SUBSCRIPTION_ID to subscriptionId,
            INPUT_SMS_SIM_SLOT to simSlot
        )

        val workRequest = OneTimeWorkRequestBuilder<SmsProcessingWorker>()
            .setInputData(inputData)
            // 用短信内容做唯一 tag，防止重复处理同一条短信
            .addTag("sms_process_${body.hashCode()}")
            .setBackoffCriteria(
                BackoffPolicy.LINEAR,
                WorkRequest.MIN_BACKOFF_MILLIS,
                java.util.concurrent.TimeUnit.MILLISECONDS
            )
            .build()

        WorkManager.getInstance(context).enqueueUniqueWork(
            "sms_${sender}_${timestamp}_${subscriptionId}_${body.hashCode()}",
            ExistingWorkPolicy.KEEP,  // 同一条短信重复到达时保留首次任务
            workRequest
        )

        Log.d(TAG, "Submitted SMS processing task for: ${body.take(30)}...")
    }

    private fun resolveSubscriptionId(intent: Intent): Int {
        return intent.getIntExtra("subscription", -1)
            .takeIf { it >= 0 }
            ?: intent.getIntExtra("subscription_id", -1).takeIf { it >= 0 }
            ?: intent.getIntExtra("sub_id", -1)
    }

    private fun resolveSimSlot(intent: Intent): Int {
        return intent.getIntExtra("slot", -1)
            .takeIf { it >= 0 }
            ?: intent.getIntExtra("slot_id", -1).takeIf { it >= 0 }
            ?: intent.getIntExtra("simSlot", -1).takeIf { it >= 0 }
            ?: intent.getIntExtra("sim_id", -1)
    }
}
