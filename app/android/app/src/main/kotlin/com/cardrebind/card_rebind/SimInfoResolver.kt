package com.cardrebind.card_rebind

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.telephony.SubscriptionInfo
import android.telephony.SubscriptionManager
import androidx.core.content.ContextCompat

data class ResolvedSimInfo(
    val subscriptionId: Int = -1,
    val simSlot: Int = -1,
    val phoneNumber: String? = null,
    val isActiveOnDevice: Boolean = false
)

object SimInfoResolver {
    fun hasPhonePermission(context: Context): Boolean {
        val phoneStateGranted = ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.READ_PHONE_STATE
        ) == PackageManager.PERMISSION_GRANTED
        val phoneNumberGranted = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            ContextCompat.checkSelfPermission(
                context,
                Manifest.permission.READ_PHONE_NUMBERS
            ) == PackageManager.PERMISSION_GRANTED
        } else {
            false
        }

        return phoneStateGranted || phoneNumberGranted
    }

    fun resolve(
        context: Context,
        subscriptionId: Int = -1,
        simSlot: Int = -1
    ): ResolvedSimInfo {
        val subscriptions = getActiveSubscriptions(context)
        val matched = subscriptions.firstOrNull { info ->
            (subscriptionId >= 0 && info.subscriptionId == subscriptionId) ||
                (simSlot >= 0 && info.simSlotIndex == simSlot)
        }

        if (matched == null) {
            return ResolvedSimInfo(
                subscriptionId = subscriptionId,
                simSlot = simSlot,
                isActiveOnDevice = false
            )
        }

        return ResolvedSimInfo(
            subscriptionId = matched.subscriptionId,
            simSlot = matched.simSlotIndex,
            phoneNumber = readPhoneNumber(context, matched)?.takeIf { it.isNotBlank() },
            isActiveOnDevice = true
        )
    }

    fun getActiveSubscriptions(context: Context): List<SubscriptionInfo> {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.LOLLIPOP_MR1) {
            return emptyList()
        }
        if (!hasPhonePermission(context)) {
            return emptyList()
        }

        val manager = context.getSystemService(Context.TELEPHONY_SUBSCRIPTION_SERVICE)
            as? SubscriptionManager ?: return emptyList()
        return runCatching { manager.activeSubscriptionInfoList ?: emptyList() }
            .getOrElse { emptyList() }
    }

    private fun readPhoneNumber(context: Context, info: SubscriptionInfo): String? {
        return runCatching {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                val manager = context.getSystemService(Context.TELEPHONY_SUBSCRIPTION_SERVICE)
                    as? SubscriptionManager ?: return@runCatching null
                manager.getPhoneNumber(info.subscriptionId)
            } else {
                @Suppress("DEPRECATION")
                info.number
            }
        }.getOrNull()?.trim()
    }
}
