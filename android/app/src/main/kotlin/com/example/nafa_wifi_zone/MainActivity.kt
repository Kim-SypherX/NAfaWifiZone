package com.example.nafa_wifi_zone

import android.Manifest
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "nafa/passerelle_sms"
    private val smsPermissionRequest = 4401
    private var pendingPermissionResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName).setMethodCallHandler { call, result ->
            when (call.method) {
                "aPermission" -> result.success(aPermissionSms())
                "demanderPermission" -> {
                    if (aPermissionSms()) {
                        result.success(true)
                    } else {
                        pendingPermissionResult = result
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) requestPermissions(arrayOf(Manifest.permission.RECEIVE_SMS, Manifest.permission.READ_SMS), smsPermissionRequest)
                    }
                }
                "tailleFile" -> result.success(SmsPasserelle.tailleFile(this))
                "viderFile" -> {
                    val main = Handler(Looper.getMainLooper())
                    Thread {
                        val n = SmsPasserelle.viderFile(applicationContext)
                        main.post { result.success(n) }
                    }.start()
                }
                // Rattrapage : relit la boite de reception (SMS recus pendant une panne)
                "lireBoite" -> {
                    if (!aPermissionSms()) {
                        result.error("PERMISSION", "Permission SMS refusee", null)
                    } else {
                        val depuis = (call.argument<Number>("depuis") ?: 0).toLong()
                        result.success(lireBoite(depuis))
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    // Avant Android 6, les permissions sont accordees a l'installation
    private fun aPermissionSms(): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.M || (
            checkSelfPermission(Manifest.permission.RECEIVE_SMS) == PackageManager.PERMISSION_GRANTED &&
                checkSelfPermission(Manifest.permission.READ_SMS) == PackageManager.PERMISSION_GRANTED
            )

    private fun lireBoite(depuis: Long): List<Map<String, Any>> {
        val out = mutableListOf<Map<String, Any>>()
        contentResolver.query(
            Uri.parse("content://sms/inbox"),
            arrayOf("address", "body", "date"),
            "date >= ?",
            arrayOf(depuis.toString()),
            "date DESC",
        )?.use { c ->
            while (c.moveToNext() && out.size < 300) {
                val from = c.getString(0) ?: continue
                if (!SmsPasserelle.expediteurAutorise(this, from)) continue
                out.add(mapOf("expediteur" to from, "contenu" to (c.getString(1) ?: ""), "recuAt" to c.getLong(2)))
            }
        }
        return out
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == smsPermissionRequest) {
            pendingPermissionResult?.success(aPermissionSms())
            pendingPermissionResult = null
        }
    }
}
