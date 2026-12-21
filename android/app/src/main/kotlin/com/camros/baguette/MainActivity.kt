package com.camros.baguette

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import android.provider.Telephony
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val smsExecutor = Executors.newSingleThreadExecutor()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.camros.baguette/sms")
            .setMethodCallHandler { call, result ->
                if (call.method != "readInbox") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val afterId = call.argument<Number>("afterId")?.toLong() ?: 0L
                smsExecutor.execute {
                    try {
                        val rows = mutableListOf<Map<String, Any?>>()
                        // Query standard SMS storage directly. No OEM-specific SQL LIMIT clause.
                        contentResolver.query(Telephony.Sms.CONTENT_URI,
                            arrayOf("_id", "address", "body", "date"),
                            "type = ? AND _id > ?", arrayOf("1", afterId.toString()), "_id ASC")?.use { cursor ->
                            while (rows.size < 200 && cursor.moveToNext()) {
                                rows.add(mapOf("id" to cursor.getLong(0), "address" to cursor.getString(1),
                                    "body" to cursor.getString(2), "date" to cursor.getLong(3)))
                            }
                        } ?: error("SMS storage is unavailable")
                        runOnUiThread { result.success(rows) }
                    } catch (e: SecurityException) {
                        runOnUiThread { result.error("permission_denied", "Allow SMS access in Android settings", null) }
                    } catch (e: Exception) {
                        runOnUiThread { result.error("sms_read_failed", e.message, null) }
                    }
                }
            }
    }
    override fun onDestroy() {
        smsExecutor.shutdown()
        super.onDestroy()
    }
}

