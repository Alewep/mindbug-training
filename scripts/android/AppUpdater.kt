package fr.alewep.mindbug_training

import android.content.Context
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.io.File
import java.net.URL
import java.net.HttpURLConnection
import java.security.MessageDigest
import java.util.concurrent.Executors

class UpdateFileProvider : FileProvider()

@Suppress("DEPRECATION")
class AppUpdater(private val activity: MainActivity) {
    companion object {
        private const val BASE = "https://github.com/Alewep/mindbug-training/releases"
        private const val APK = "Mindbug-Training.apk"
        private const val MAX_APK = 220L * 1024 * 1024
        private val hosts = setOf("github.com", "release-assets.githubusercontent.com", "objects.githubusercontent.com", "github-releases.githubusercontent.com")
    }
    private val worker = Executors.newSingleThreadExecutor()
    private val pm get() = activity.packageManager
    private val signatureFlag get() = if (Build.VERSION.SDK_INT >= 28) PackageManager.GET_SIGNING_CERTIFICATES else PackageManager.GET_SIGNATURES
    private fun version(p: PackageInfo): Long = if (Build.VERSION.SDK_INT >= 28) p.longVersionCode else p.versionCode.toLong()
    private fun installed(): PackageInfo = pm.getPackageInfo(activity.packageName, signatureFlag)
    private fun signatures(p: PackageInfo): Set<String> {
        val certs = if (Build.VERSION.SDK_INT >= 28) p.signingInfo?.apkContentsSigners else p.signatures
        return certs?.map { digest(it.toByteArray()) }?.toSet() ?: emptySet()
    }
    private fun hex(bytes: ByteArray) = bytes.joinToString("") { "%02x".format(it.toInt() and 255) }
    private fun digest(bytes: ByteArray) = hex(MessageDigest.getInstance("SHA-256").digest(bytes))
    private fun wifi(): Boolean {
        val cm = activity.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        if (Build.VERSION.SDK_INT >= 23) {
            val cap = cm.getNetworkCapabilities(cm.activeNetwork) ?: return false
            return cap.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)
        }
        return cm.activeNetworkInfo?.type == ConnectivityManager.TYPE_WIFI
    }
    private fun open(initial: String, wifiOnly: Boolean = false): HttpURLConnection {
        var url = URL(initial)
        repeat(8) {
            if (wifiOnly && !wifi()) error("Connecte-toi au Wi-Fi pour télécharger.")
            require(url.protocol == "https" && url.host in hosts && url.userInfo == null && (url.port == -1 || url.port == 443)) { "Adresse de mise à jour refusée." }
            val connection = url.openConnection() as HttpURLConnection
            connection.instanceFollowRedirects = false
            connection.connectTimeout = 10000
            connection.readTimeout = 20000
            connection.setRequestProperty("User-Agent", "Mindbug-Training-Updater")
            connection.setRequestProperty("Accept-Encoding", "identity")
            val status = connection.responseCode
            if (status in 300..399) {
                val next = connection.getHeaderField("Location")
                connection.disconnect()
                require(!next.isNullOrBlank()) { "Redirection invalide." }
                url = URL(url, next)
            } else return connection
        }
        error("Trop de redirections.")
    }
    private data class Release(val tag: String,val name: String,val code: Long,val size: Long,val sha: String,val notes: String)
    private fun manifest(): Release? {
        val connection = open("$BASE/latest/download/update.json")
        try {
            if (connection.responseCode == 404) return null
            check(connection.responseCode == 200) { "GitHub : HTTP ${connection.responseCode}" }
            val buffer = ByteArray(4096)
            val bytes = java.io.ByteArrayOutputStream()
            connection.inputStream.use { input ->
                while (true) {
                    val n = input.read(buffer)
                    if (n < 0) break
                    check(bytes.size() + n <= 65536) { "Manifest trop volumineux." }
                    bytes.write(buffer,0,n)
                }
            }
            val j = JSONObject(bytes.toString("UTF-8"))
            require(j.getInt("schema") == 1 && j.getString("package") == activity.packageName)
            require(j.getString("apk") == APK)
            val tag = j.getString("tag")
            val name = j.getString("version")
            val code = j.getLong("versionCode")
            val size = j.getLong("size")
            val sha = j.getString("sha256").lowercase()
            require(Regex("v[0-9]+\\.[0-9]+\\.[0-9]+-b[0-9]+").matches(tag))
            require(Regex("[0-9]+\\.[0-9]+\\.[0-9]+").matches(name))
            require(tag == "v$name-b$code" && code in 1..2100000000L && size in 1..MAX_APK)
            require(Regex("[a-f0-9]{64}").matches(sha))
            return Release(tag,name,code,size,sha,j.optString("notes","").take(8000))
        } finally { connection.disconnect() }
    }
    private fun verifiedDownload(tag: String, wifiOnly: Boolean, channel: MethodChannel): File {
        val r = manifest() ?: error("Aucune version publiée.")
        require(r.tag == tag && r.code > version(installed())) { "La version a changé ou n'est plus récente. Relance la vérification." }
        val dir = File(activity.cacheDir,"updates").apply { mkdirs() }
        dir.listFiles()?.forEach { it.delete() }
        val part = File(dir,"download.part")
        val apk = File(dir,APK)
        val hash = MessageDigest.getInstance("SHA-256")
        val connection = open("$BASE/download/${r.tag}/$APK",wifiOnly)
        try {
            check(connection.responseCode == 200) { "Téléchargement HTTP ${connection.responseCode}" }
            var count = 0L
            var previous = -1
            connection.inputStream.use { input ->
                part.outputStream().use { out ->
                    val buf = ByteArray(65536)
                    while (true) {
                        if (wifiOnly && !wifi()) error("Wi-Fi interrompu. Téléchargement arrêté.")
                        val n = input.read(buf)
                        if (n < 0) break
                        count += n
                        require(count <= r.size && count <= MAX_APK) { "Taille APK invalide." }
                        hash.update(buf,0,n); out.write(buf,0,n)
                        val progress = (count * 100 / r.size).toInt()
                        if (progress != previous) {
                            previous = progress
                            activity.runOnUiThread { channel.invokeMethod("progress",progress) }
                        }
                    }
                }
            }
            require(count == r.size && hex(hash.digest()) == r.sha) { "Empreinte SHA-256 incorrecte." }
            check(part.renameTo(apk)) { "Impossible de préparer le fichier." }
            val candidate = pm.getPackageArchiveInfo(apk.absolutePath,signatureFlag) ?: error("APK invalide.")
            val current = installed()
            require(candidate.packageName == activity.packageName && version(candidate) == r.code && version(candidate) > version(current)) { "Identité ou version APK incorrecte." }
            val a = signatures(candidate); val b = signatures(current)
            require(a.isNotEmpty() && a == b) { "Signature différente : installation initiale manuelle nécessaire." }
            return apk
        } catch(e: Exception) { part.delete(); apk.delete(); throw e }
        finally { connection.disconnect() }
    }
    fun register(messenger: BinaryMessenger) {
        val channel = MethodChannel(messenger,"mindbug_training/updater")
        channel.setMethodCallHandler { call,result ->
            when(call.method) {
                "installed" -> {
                    val p = installed()
                    result.success(mapOf("version" to (p.versionName ?: "?"),"code" to version(p)))
                }
                "check" -> worker.execute {
                    try {
                        val r = manifest()
                        val p = installed()
                        val reply = if (r == null || r.code <= version(p)) null else mapOf(
                            "tag" to r.tag,"version" to r.name,"code" to r.code,"size" to r.size,"notes" to r.notes)
                        activity.runOnUiThread { result.success(reply) }
                    } catch(e: Exception) { activity.runOnUiThread { result.error("check",e.message ?: "Vérification impossible.",null) } }
                }
                "install" -> {
                    val tag = call.argument<String>("tag")
                    val wifiOnly = call.argument<Boolean>("wifiOnly") ?: true
                    if (tag == null) { result.error("tag","Version invalide.",null); return@setMethodCallHandler }
                    if (Build.VERSION.SDK_INT >= 26 && !pm.canRequestPackageInstalls()) {
                        try {
                            activity.startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,Uri.parse("package:${activity.packageName}")))
                            result.success("permission")
                        } catch(e: Exception) { result.error("permission","Autorise les installations depuis cette application dans Android.",null) }
                        return@setMethodCallHandler
                    }
                    worker.execute {
                        try {
                            val apk = verifiedDownload(tag,wifiOnly,channel)
                            activity.runOnUiThread {
                                try {
                                    val uri = FileProvider.getUriForFile(activity,"${activity.packageName}.updates",apk)
                                    val intent = Intent(Intent.ACTION_VIEW)
                                        .setDataAndType(uri,"application/vnd.android.package-archive")
                                        .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                    activity.startActivity(intent)
                                    result.success("installer")
                                } catch(e: Exception) { result.error("install",e.message ?: "Installateur indisponible.",null) }
                            }
                        } catch(e: Exception) { activity.runOnUiThread { result.error("download",e.message ?: "Téléchargement impossible.",null) } }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }
}
