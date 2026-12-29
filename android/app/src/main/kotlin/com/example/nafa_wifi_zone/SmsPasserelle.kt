package com.example.nafa_wifi_zone

import android.content.Context
import android.content.SharedPreferences
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL

/**
 * Passerelle SMS Nafa : transmet au serveur les SMS de confirmation Orange Money
 * recus sur le telephone marchand. Les SMS non transmis (pas d'Internet) sont mis
 * en file d'attente et renvoyes au prochain SMS ou depuis l'application.
 *
 * La configuration est ecrite par Flutter (shared_preferences) :
 *   flutter.passerelle_actif (bool), flutter.passerelle_url, flutter.passerelle_jeton,
 *   flutter.passerelle_expediteurs (liste separee par des virgules).
 */
object SmsPasserelle {
    private const val FLUTTER_PREFS = "FlutterSharedPreferences"
    private const val QUEUE_PREFS = "nafa_passerelle"
    private const val QUEUE_KEY = "file_attente"
    private const val MAX_QUEUE = 500

    private fun flutterPrefs(ctx: Context): SharedPreferences =
        ctx.getSharedPreferences(FLUTTER_PREFS, Context.MODE_PRIVATE)

    fun estActive(ctx: Context): Boolean =
        flutterPrefs(ctx).getBoolean("flutter.passerelle_actif", false)

    /** Filtre local (le serveur refiltre de son cote) : evite d'envoyer les SMS personnels. */
    fun expediteurAutorise(ctx: Context, expediteur: String): Boolean {
        val liste = flutterPrefs(ctx).getString("flutter.passerelle_expediteurs", null)
            ?: "OrangeMoney,Orange Money,ORANGE MONEY,OMoney,Orange"
        val e = expediteur.replace(" ", "").lowercase()
        return liste.split(",").map { it.replace(" ", "").lowercase() }.any { it.isNotEmpty() && it == e }
    }

    @Synchronized
    fun ajouterEnFile(ctx: Context, expediteur: String, contenu: String, recuAt: Long) {
        val prefs = ctx.getSharedPreferences(QUEUE_PREFS, Context.MODE_PRIVATE)
        val file = JSONArray(prefs.getString(QUEUE_KEY, "[]"))
        val msg = JSONObject()
            .put("expediteur", expediteur)
            .put("contenu", contenu)
            .put("recuAt", recuAt)
            .put("appareil", android.os.Build.MODEL)
        file.put(msg)
        while (file.length() > MAX_QUEUE) file.remove(0)
        prefs.edit().putString(QUEUE_KEY, file.toString()).apply()
    }

    fun tailleFile(ctx: Context): Int =
        JSONArray(ctx.getSharedPreferences(QUEUE_PREFS, Context.MODE_PRIVATE).getString(QUEUE_KEY, "[]")).length()

    /**
     * Envoie toute la file au serveur. A appeler hors du thread principal.
     * @return nombre de SMS transmis (0 si echec : la file est conservee)
     */
    @Synchronized
    fun viderFile(ctx: Context): Int {
        val prefs = ctx.getSharedPreferences(QUEUE_PREFS, Context.MODE_PRIVATE)
        val file = JSONArray(prefs.getString(QUEUE_KEY, "[]"))
        if (file.length() == 0) return 0
        val ok = envoyer(ctx, file)
        if (ok) prefs.edit().putString(QUEUE_KEY, "[]").apply()
        return if (ok) file.length() else 0
    }

    private fun envoyer(ctx: Context, messages: JSONArray): Boolean {
        val p = flutterPrefs(ctx)
        val base = p.getString("flutter.passerelle_url", null)?.trimEnd('/') ?: return false
        val jeton = p.getString("flutter.passerelle_jeton", null) ?: return false
        var conn: HttpURLConnection? = null
        return try {
            conn = (URL("$base/paiements/sms").openConnection() as HttpURLConnection).apply {
                requestMethod = "POST"
                connectTimeout = 10000
                readTimeout = 15000
                doOutput = true
                setRequestProperty("Content-Type", "application/json")
                setRequestProperty("X-Passerelle-Token", jeton)
            }
            conn.outputStream.use { it.write(JSONObject().put("messages", messages).toString().toByteArray()) }
            conn.responseCode in 200..299
        } catch (e: Exception) {
            false
        } finally {
            conn?.disconnect()
        }
    }
}
