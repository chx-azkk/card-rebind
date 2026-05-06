package com.cardrebind.card_rebind

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

class RestartKeepAliveReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        KeepAliveForegroundService.start(context)
    }
}
