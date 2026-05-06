package com.cardrebind.card_rebind

import android.Manifest
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.provider.Telephony
import android.util.Log
import androidx.annotation.NonNull
import androidx.core.content.ContextCompat
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject

class SmsPlugin : FlutterPlugin, EventChannel.StreamHandler {
    private lateinit var eventChannel: EventChannel
    private lateinit var methodChannel: MethodChannel
    private var eventSink: EventChannel.EventSink? = null
    private var smsReceiver: BroadcastReceiver? = null
    private var applicationContext: Context? = null

    companion object {
        const val TAG = "SmsPlugin"
        const val EVENT_CHANNEL = "com.cardrebind/sms_event"
        const val METHOD_CHANNEL = "com.cardrebind/sms_method"

        internal const val PREFS_NAME = "cardrebind_prefs"
        internal const val KEY_ENGINE_MODE = "engine_mode"
        internal const val KEY_AUTO_SCAN_ENABLED = "auto_scan_enabled"
        internal const val KEY_NOTIFICATION_ENABLED = "notification_enabled"
        internal const val KEY_PENDING_SMS_QUEUE = "pending_sms_queue"
    }

    override fun onAttachedToEngine(@NonNull binding: FlutterPlugin.FlutterPluginBinding) {
        applicationContext = binding.applicationContext
        NotificationHelper.createNotificationChannel(binding.applicationContext)

        eventChannel = EventChannel(binding.binaryMessenger, EVENT_CHANNEL)
        eventChannel.setStreamHandler(this)

        methodChannel = MethodChannel(binding.binaryMessenger, METHOD_CHANNEL)
        methodChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "syncConfig" -> handleSyncConfig(call, result)
                "consumePendingSmsEvents" -> handleConsumePendingSmsEvents(result)
                "clearPendingSmsEvents" -> handleClearPendingSmsEvents(result)
                "requestNotificationPermission" -> handleRequestNotificationPermission(result)
                "readSmsHistory" -> handleReadSmsHistory(call, result)
                "openAutoStartSettings" -> handleOpenAutoStartSettings(result)
                "openNotificationListenerSettings" -> handleOpenNotificationListenerSettings(result)
                "openBatteryOptimizationSettings" -> handleOpenBatteryOptimizationSettings(result)
                "openBatteryStrategySettings" -> handleOpenBatteryStrategySettings(result)
                else -> result.notImplemented()
            }
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
        smsReceiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context?, intent: Intent?) {
                if (intent?.action != "com.cardrebind.SMS_RECEIVED") return

                val data = mapOf(
                    "sender" to intent.getStringExtra("address"),
                    "body" to intent.getStringExtra("body"),
                    "date" to intent.getLongExtra("date", System.currentTimeMillis()),
                    "subscription_id" to intent.getIntExtra("subscription_id", -1),
                    "sim_slot" to intent.getIntExtra("sim_slot", -1),
                    "phone_number" to intent.getStringExtra("phone_number"),
                    "hash" to intent.getStringExtra("hash")
                )
                try {
                    eventSink?.success(data)
                } catch (_: Exception) {
                }
            }
        }

        val filter = IntentFilter("com.cardrebind.SMS_RECEIVED")
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            applicationContext?.registerReceiver(smsReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            applicationContext?.registerReceiver(smsReceiver, filter)
        }
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
        try {
            smsReceiver?.let { applicationContext?.unregisterReceiver(it) }
        } catch (_: Exception) {
        }
        smsReceiver = null
    }

    override fun onDetachedFromEngine(@NonNull binding: FlutterPlugin.FlutterPluginBinding) {
        eventChannel.setStreamHandler(null)
        methodChannel.setMethodCallHandler(null)
        onCancel(null)
    }

    private fun handleSyncConfig(call: MethodCall, result: MethodChannel.Result) {
        try {
            val args = call.arguments as? Map<*, *> ?: run {
                result.error("INVALID_ARGS", "Expected a Map argument", null)
                return
            }
            val prefs = applicationContext?.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                ?: run {
                    result.error("NO_CONTEXT", "Application context not available", null)
                    return
                }

            prefs.edit().apply {
                putString(KEY_ENGINE_MODE, args[KEY_ENGINE_MODE] as? String ?: "regex")
                putBoolean(KEY_AUTO_SCAN_ENABLED, args[KEY_AUTO_SCAN_ENABLED] as? Boolean ?: true)
                putBoolean(KEY_NOTIFICATION_ENABLED, args[KEY_NOTIFICATION_ENABLED] as? Boolean ?: true)
                apply()
            }
            result.success(true)
        } catch (e: Exception) {
            Log.e(TAG, "Failed to sync config: ${e.message}", e)
            result.error("SYNC_ERROR", e.message, null)
        }
    }

    private fun handleConsumePendingSmsEvents(result: MethodChannel.Result) {
        val prefs = applicationContext?.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            ?: run {
                result.error("NO_CONTEXT", "Application context not available", null)
                return
            }

        val queueText = prefs.getString(KEY_PENDING_SMS_QUEUE, "[]") ?: "[]"
        val payload = mutableListOf<Map<String, Any?>>()
        val queue = runCatching { JSONArray(queueText) }.getOrElse { JSONArray() }
        for (index in 0 until queue.length()) {
            val item = queue.optJSONObject(index) ?: continue
            payload.add(
                mapOf(
                    "sender" to if (item.has("sender")) item.optString("sender") else null,
                    "body" to item.optString("body", ""),
                    "date" to item.optLong("date", System.currentTimeMillis()),
                    "subscription_id" to item.optInt("subscription_id", -1),
                    "sim_slot" to item.optInt("sim_slot", -1),
                    "phone_number" to if (item.has("phone_number")) item.optString("phone_number") else null,
                    "hash" to if (item.has("hash")) item.optString("hash") else null
                )
            )
        }

        prefs.edit().remove(KEY_PENDING_SMS_QUEUE).apply()
        result.success(payload)
    }

    private fun handleClearPendingSmsEvents(result: MethodChannel.Result) {
        val prefs = applicationContext?.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            ?: run {
                result.error("NO_CONTEXT", "Application context not available", null)
                return
            }
        prefs.edit().remove(KEY_PENDING_SMS_QUEUE).apply()
        result.success(true)
    }

    private fun handleRequestNotificationPermission(result: MethodChannel.Result) {
        val needsPermission = Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU
        result.success(needsPermission)
    }

    private fun handleReadSmsHistory(call: MethodCall, result: MethodChannel.Result) {
        try {
            val context = applicationContext
            if (context == null) {
                result.error("NO_CONTEXT", "Application context not available", null)
                return
            }

            val granted = ContextCompat.checkSelfPermission(
                context,
                Manifest.permission.READ_SMS
            ) == PackageManager.PERMISSION_GRANTED

            if (!granted) {
                result.success(emptyList<Map<String, Any?>>())
                return
            }

            val limit = call.argument<Int>("limit")?.coerceIn(1, 500)
            val startDate = call.argument<Long>("start_date")
            val endDate = call.argument<Long>("end_date")
            val projection = arrayOf(
                Telephony.Sms.ADDRESS,
                Telephony.Sms.BODY,
                Telephony.Sms.DATE,
                "sub_id"
            )
            val selectionParts = mutableListOf<String>()
            val selectionArgs = mutableListOf<String>()
            if (startDate != null) {
                selectionParts += "${Telephony.Sms.DATE} >= ?"
                selectionArgs += startDate.toString()
            }
            if (endDate != null) {
                selectionParts += "${Telephony.Sms.DATE} <= ?"
                selectionArgs += endDate.toString()
            }

            val cursor = context.contentResolver.query(
                Telephony.Sms.CONTENT_URI,
                projection,
                selectionParts.takeIf { it.isNotEmpty() }?.joinToString(" AND "),
                selectionArgs.takeIf { it.isNotEmpty() }?.toTypedArray(),
                "${Telephony.Sms.DATE} DESC"
            )

            if (cursor == null) {
                result.success(emptyList<Map<String, Any?>>())
                return
            }

            cursor.use {
                val addressIndex = it.getColumnIndex(Telephony.Sms.ADDRESS)
                val bodyIndex = it.getColumnIndex(Telephony.Sms.BODY)
                val dateIndex = it.getColumnIndex(Telephony.Sms.DATE)
                val subIdIndex = it.getColumnIndex("sub_id")
                val messages = mutableListOf<Map<String, Any?>>()

                while (it.moveToNext() && (limit == null || messages.size < limit)) {
                    val address = if (addressIndex >= 0) it.getString(addressIndex) else null
                    val body = if (bodyIndex >= 0) it.getString(bodyIndex) else ""
                    val date = if (dateIndex >= 0) it.getLong(dateIndex) else System.currentTimeMillis()
                    val subId = if (subIdIndex >= 0) it.getInt(subIdIndex) else -1
                    val simInfo = SimInfoResolver.resolve(context = context, subscriptionId = subId)

                    messages.add(
                        mapOf(
                            "address" to address,
                            "body" to body,
                            "date" to date,
                            "subscription_id" to simInfo.subscriptionId,
                            "sim_slot" to simInfo.simSlot,
                            "phone_number" to simInfo.phoneNumber
                        )
                    )
                }

                result.success(messages)
            }
        } catch (e: Exception) {
            Log.e(TAG, "Failed to read SMS history: ${e.message}", e)
            result.error("READ_SMS_ERROR", e.message, null)
        }
    }

    private fun handleOpenAutoStartSettings(result: MethodChannel.Result) {
        val context = applicationContext
        if (context == null) {
            result.error("NO_CONTEXT", "Application context not available", null)
            return
        }
        result.success(openAppDetailsSettings(context))
    }

    private fun handleOpenNotificationListenerSettings(result: MethodChannel.Result) {
        val context = applicationContext
        if (context == null) {
            result.error("NO_CONTEXT", "Application context not available", null)
            return
        }
        result.success(openAppDetailsSettings(context))
    }

    private fun handleOpenBatteryOptimizationSettings(result: MethodChannel.Result) {
        val context = applicationContext
        if (context == null) {
            result.error("NO_CONTEXT", "Application context not available", null)
            return
        }
        result.success(openAppDetailsSettings(context))
    }

    private fun handleOpenBatteryStrategySettings(result: MethodChannel.Result) {
        val context = applicationContext
        if (context == null) {
            result.error("NO_CONTEXT", "Application context not available", null)
            return
        }
        result.success(openAppDetailsSettings(context))
    }

    private fun openAppDetailsSettings(context: Context): Boolean {
        val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
            data = Uri.parse("package:${context.packageName}")
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        return try {
            context.startActivity(intent)
            true
        } catch (e: Exception) {
            Log.w(TAG, "Failed to open app details settings: ${e.message}")
            false
        }
    }
}
