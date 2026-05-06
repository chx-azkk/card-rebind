package com.cardrebind.card_rebind

import android.content.Context
import android.content.SharedPreferences
import android.util.Log
import androidx.work.CoroutineWorker
import androidx.work.WorkerParameters
import org.json.JSONArray
import org.json.JSONObject
import java.security.MessageDigest

class SmsProcessingWorker(
    context: Context,
    params: WorkerParameters
) : CoroutineWorker(context, params) {

    private data class WorkerIdentifyResult(
        val platformName: String?,
        val isBindAction: Boolean
    )

    companion object {
        const val TAG = "SmsProcessingWorker"
    }

    override suspend fun doWork(): Result {
        val sender = inputData.getString(SmsReceiver.INPUT_SMS_SENDER) ?: ""
        val body = inputData.getString(SmsReceiver.INPUT_SMS_BODY) ?: ""
        val date = inputData.getLong(SmsReceiver.INPUT_SMS_DATE, System.currentTimeMillis())
        val subscriptionId = inputData.getInt(SmsReceiver.INPUT_SMS_SUBSCRIPTION_ID, -1)
        val simSlot = inputData.getInt(SmsReceiver.INPUT_SMS_SIM_SLOT, -1)

        if (body.isBlank()) {
            return Result.success()
        }

        val prefs = applicationContext.getSharedPreferences(
            SmsPlugin.PREFS_NAME,
            Context.MODE_PRIVATE
        )
        if (!prefs.getBoolean(SmsPlugin.KEY_AUTO_SCAN_ENABLED, true)) {
            return Result.success()
        }

        return try {
            processSms(prefs, sender, body, date, subscriptionId, simSlot)
            Result.success()
        } catch (e: Exception) {
            Log.e(TAG, "Failed to process SMS: ${e.message}", e)
            Result.success()
        }
    }

    private fun processSms(
        prefs: SharedPreferences,
        sender: String,
        body: String,
        date: Long,
        subscriptionId: Int,
        simSlot: Int
    ) {
        val notificationEnabled = prefs.getBoolean(SmsPlugin.KEY_NOTIFICATION_ENABLED, true)
        val simInfo = SimInfoResolver.resolve(
            context = applicationContext,
            subscriptionId = subscriptionId,
            simSlot = simSlot
        )
        val smsHash = buildSmsHash(sender, body, date, simInfo.subscriptionId)

        enqueuePendingSmsEvent(
            prefs = prefs,
            payload = JSONObject().apply {
                put("sender", sender)
                put("body", body)
                put("date", date)
                put("subscription_id", simInfo.subscriptionId)
                put("sim_slot", simInfo.simSlot)
                if (!simInfo.phoneNumber.isNullOrBlank()) {
                    put("phone_number", simInfo.phoneNumber)
                }
                put("hash", smsHash)
            }
        )

        val identifyResult = identifyPlatform(body)
        if (identifyResult.isBindAction && notificationEnabled) {
            NotificationHelper.sendSmsNotification(
                applicationContext,
                identifyResult.platformName ?: "新平台",
                body.take(50),
                simSlot = simInfo.simSlot
            )
        }
    }

    private fun enqueuePendingSmsEvent(
        prefs: SharedPreferences,
        payload: JSONObject
    ) {
        val smsHash = payload.optString("hash")
        val existing = runCatching {
            JSONArray(prefs.getString(SmsPlugin.KEY_PENDING_SMS_QUEUE, "[]") ?: "[]")
        }.getOrElse { JSONArray() }

        for (index in 0 until existing.length()) {
            val item = existing.optJSONObject(index) ?: continue
            if (item.optString("hash") == smsHash) {
                return
            }
        }

        existing.put(payload)
        val trimmed = JSONArray()
        val start = maxOf(0, existing.length() - 200)
        for (index in start until existing.length()) {
            trimmed.put(existing.optJSONObject(index))
        }
        prefs.edit().putString(SmsPlugin.KEY_PENDING_SMS_QUEUE, trimmed.toString()).apply()
    }

    private fun identifyPlatform(body: String): WorkerIdentifyResult {
        val signatureRegex = Regex("""\u3010(.+?)\u3011""")
        val match = signatureRegex.find(body)
            ?: return WorkerIdentifyResult(platformName = null, isBindAction = false)

        val bindingKeywords = listOf(
            "\u9A8C\u8BC1\u7801",
            "\u9A8C\u8BC1",
            "\u52A8\u6001\u5BC6\u7801",
            "\u6821\u9A8C\u7801",
            "\u767B\u5F55\u7801"
        )
        val isBindingSms = bindingKeywords.any { keyword -> body.contains(keyword) }
        if (!isBindingSms) {
            return WorkerIdentifyResult(platformName = null, isBindAction = false)
        }

        return WorkerIdentifyResult(
            platformName = cleanPlatformName(match.groupValues[1].trim()),
            isBindAction = true
        )
    }

    private fun cleanPlatformName(raw: String): String {
        var name = raw.trim()
        val suffixes = listOf(
            "\u5B98\u65B9",
            "\u5BA2\u670D",
            "\u670D\u52A1",
            "\u901A\u77E5",
            "\u4E2D\u5FC3"
        )
        for (suffix in suffixes) {
            if (name.endsWith(suffix)) {
                name = name.removeSuffix(suffix).trim()
            }
        }
        return name
    }

    private fun buildSmsHash(
        sender: String,
        body: String,
        date: Long,
        subscriptionId: Int
    ): String {
        val raw = listOf(sender, body, date.toString(), subscriptionId.toString())
            .joinToString("|")
        val digest = MessageDigest.getInstance("SHA-256")
            .digest(raw.toByteArray(Charsets.UTF_8))
        return digest.joinToString("") { "%02x".format(it) }
    }
}
