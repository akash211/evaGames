package com.evagames.fashion_studio

import android.Manifest
import android.app.Activity
import android.content.ContentValues
import android.content.Intent
import android.provider.MediaStore.ACTION_PICK_IMAGES
import android.content.pm.PackageManager
import android.media.MediaScannerConnection
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        installCrashLog()
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "evagames/gallery").setMethodCallHandler { call, result ->
            if (call.method != "saveImage") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val bytes = call.argument<ByteArray>("bytes")
            val name = call.argument<String>("name") ?: "look"
            if (bytes == null) {
                result.success(false)
                return@setMethodCallHandler
            }
            if (Build.VERSION.SDK_INT < 29 &&
                checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) != PackageManager.PERMISSION_GRANTED) {
                // Android 7-9: ask once, then save if allowed
                pendingSave = Triple(bytes, name, result)
                requestPermissions(arrayOf(Manifest.permission.WRITE_EXTERNAL_STORAGE), saveRequest)
                return@setMethodCallHandler
            }
            result.success(saveToGallery(bytes, name))
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "evagames/makeme").setMethodCallHandler { call, result ->
            if (call.method != "pickAndAnalyse") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            pendingPick?.success(mapOf("error" to "busy"))
            pendingPick = result
            // system photo picker: no storage permission; the app sees only the one photo chosen
            val intent = if (Build.VERSION.SDK_INT >= 33) Intent(ACTION_PICK_IMAGES)
                         else Intent(Intent.ACTION_GET_CONTENT).setType("image/*").addCategory(Intent.CATEGORY_OPENABLE)
            startActivityForResult(intent, pickRequest)
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "evagames/sys").setMethodCallHandler { call, result ->
            if (call.method == "info") {
                val pi = packageManager.getPackageInfo(packageName, 0)
                @Suppress("DEPRECATION")
                val build = if (Build.VERSION.SDK_INT >= 28) pi.longVersionCode else pi.versionCode.toLong()
                result.success(mapOf("version" to pi.versionName, "build" to build.toString(), "model" to
                    "${Build.MANUFACTURER} ${Build.MODEL}", "android" to Build.VERSION.RELEASE, "sdk" to Build.VERSION.SDK_INT))
            } else {
                result.notImplemented()
            }
        }
    }

    private val saveRequest = 4107
    private val pickRequest = 4108
    private var pendingPick: MethodChannel.Result? = null

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != pickRequest) return
        val result = pendingPick ?: return
        pendingPick = null
        // some photo pickers return the choice in clipData even for a single photo
        val uri = data?.data ?: data?.clipData?.takeIf { it.itemCount > 0 }?.getItemAt(0)?.uri
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(mapOf("error" to "cancelled"))
            return
        }
        Thread {
            val out = try { MakeMe.analyse(this, uri) } catch (e: Throwable) {
                // the reason only (class + message), never the photo
                android.util.Log.w("EvaMakeMe", "analyse failed", e)
                mapOf("error" to "failed", "reason" to "${e.javaClass.simpleName}: ${e.message?.take(160)}")
            }
            runOnUiThread { result.success(out) }
        }.start()
    }
    private var pendingSave: Triple<ByteArray, String, MethodChannel.Result>? = null

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != saveRequest) return
        val p = pendingSave ?: return
        pendingSave = null
        val ok = grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
        p.third.success(ok && saveToGallery(p.first, p.second))
    }

    /** Photo Shoot (0.3): writes a PNG to Pictures/EvaGames so it shows in the phone's gallery. Local only. */
    private fun saveToGallery(bytes: ByteArray, name: String): Boolean = try {
        val file = "${name.replace(Regex("[^A-Za-z0-9_-]"), "_")}.png"
        if (Build.VERSION.SDK_INT >= 29) {
            val values = ContentValues().apply {
                put(MediaStore.Images.Media.DISPLAY_NAME, file)
                put(MediaStore.Images.Media.MIME_TYPE, "image/png")
                put(MediaStore.Images.Media.RELATIVE_PATH, Environment.DIRECTORY_PICTURES + "/EvaGames")
                put(MediaStore.Images.Media.IS_PENDING, 1)
            }
            val uri = contentResolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)!!
            contentResolver.openOutputStream(uri)!!.use { it.write(bytes) }
            values.clear()
            values.put(MediaStore.Images.Media.IS_PENDING, 0)
            contentResolver.update(uri, values, null, null)
        } else {
            @Suppress("DEPRECATION")
            val dir = File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_PICTURES), "EvaGames")
            dir.mkdirs()
            val out = File(dir, file)
            out.writeBytes(bytes)
            MediaScannerConnection.scanFile(this, arrayOf(out.absolutePath), arrayOf("image/png"), null)
        }
        true
    } catch (_: Throwable) {
        false
    }

    /** Native crashes go to the same daily file as the Dart log (files/logs/evagames-YYYY-MM-DD.log). */
    private fun installCrashLog() {
        val dir = File(getExternalFilesDir(null) ?: filesDir, "logs")
        val previous = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { thread, e ->
            try {
                dir.mkdirs()
                val day = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())
                val now = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS", Locale.US).format(Date())
                File(dir, "evagames-$day.log").appendText("$now [native-crash] thread ${thread.name}: ${e.stackTraceToString()}\n")
            } catch (_: Throwable) {
            }
            previous?.uncaughtException(thread, e)
        }
    }
}
