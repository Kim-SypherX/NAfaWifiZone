package com.example.nafa_wifi_zone

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.provider.Telephony

/**
 * Recoit chaque SMS entrant (meme application fermee) et transmet ceux d'Orange Money.
 */
class SmsPasserelleReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Telephony.Sms.Intents.SMS_RECEIVED_ACTION) return
        if (!SmsPasserelle.estActive(context)) return

        val parts = Telephony.Sms.Intents.getMessagesFromIntent(intent) ?: return
        // Un SMS long arrive en plusieurs morceaux : on les recolle par expediteur
        val parExpediteur = linkedMapOf<String, Pair<StringBuilder, Long>>()
        for (sms in parts) {
            val from = sms.displayOriginatingAddress ?: continue
            val entry = parExpediteur.getOrPut(from) { Pair(StringBuilder(), sms.timestampMillis) }
            entry.first.append(sms.displayMessageBody ?: "")
        }

        var aEnvoyer = false
        for ((from, entry) in parExpediteur) {
            if (!SmsPasserelle.expediteurAutorise(context, from)) continue
            SmsPasserelle.ajouterEnFile(context, from, entry.first.toString(), entry.second)
            aEnvoyer = true
        }
        if (!aEnvoyer) return

        val pending = goAsync()
        Thread {
            try {
                SmsPasserelle.viderFile(context)
            } finally {
                pending.finish()
            }
        }.start()
    }
}
