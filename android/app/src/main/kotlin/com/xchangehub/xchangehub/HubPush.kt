package com.xchangehub.xchangehub

import android.app.*
import android.content.Context
import android.content.Intent
import android.os.Build
import com.google.firebase.auth.FirebaseAuth
import com.google.firebase.FirebaseApp
import java.net.URL
import javax.net.ssl.HttpsURLConnection
import org.json.JSONObject
import com.google.firebase.messaging.FirebaseMessaging
import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage
import java.security.MessageDigest

class HubPush : FirebaseMessagingService() {
    companion object {
        private const val CHANNEL = "hub_updates"
        fun sync(context: Context, fresh: String? = null) {
            val manager = context.getSystemService(NotificationManager::class.java)
            if (Build.VERSION.SDK_INT >= 26) {
                manager.createNotificationChannel(NotificationChannel(CHANNEL, "Exchange requests and announcements", NotificationManager.IMPORTANCE_DEFAULT))
            }
            val prefs = context.getSharedPreferences("hub_push", Context.MODE_PRIVATE)
            val uid = FirebaseAuth.getInstance().currentUser?.uid
            if (prefs.getString("owner", null) != uid) {
                manager.cancelAll()
                prefs.edit().clear().putString("owner", uid).apply()
            }
            if (uid == null || (Build.VERSION.SDK_INT >= 24 && !manager.areNotificationsEnabled())) return
            if (fresh == null) {
                FirebaseMessaging.getInstance().token.addOnSuccessListener {
                    if (uid == FirebaseAuth.getInstance().currentUser?.uid) sync(context, it)
                }
                return
            }
            if (FirebaseApp.getInstance().options.projectId != "xchangehub-f61be") return
            val user = FirebaseAuth.getInstance().currentUser ?: return
            val id = MessageDigest.getInstance("SHA-256").digest("supabase:$uid:${user.isEmailVerified}:${user.email}:$fresh".toByteArray()).joinToString("") { "%02x".format(it) }
            val last = prefs.getLong("registered", 0L)
            if (prefs.getString("id", null) == id && System.currentTimeMillis() - last in 0L..86400000L) return
            user.getIdToken(false).addOnSuccessListener { auth ->
                val token = auth.token ?: return@addOnSuccessListener
                Thread {
                    if (FirebaseAuth.getInstance().currentUser?.uid != uid) return@Thread
                    try {
                        val conn = URL("https://upctrgobbtdcuedvgauo.supabase.co/functions/v1/mobile-push").openConnection() as HttpsURLConnection
                        try {
                            conn.instanceFollowRedirects = false
                            conn.connectTimeout = 6000
                            conn.readTimeout = 10000
                            conn.requestMethod = "POST"
                            conn.setRequestProperty("Authorization", "Bearer $token")
                            conn.setRequestProperty("Content-Type", "application/json")
                            conn.doOutput = true
                            val body = JSONObject().put("action","register").put("token",fresh)
                            conn.outputStream.use { it.write(body.toString().toByteArray()) }
                            if (conn.responseCode == 200 && prefs.getString("owner", null) == uid)
                                prefs.edit().putString("id", id).putLong("registered", System.currentTimeMillis()).apply()
                        } finally { conn.disconnect() }
                    } catch (_: java.io.IOException) {
                        // No success marker. Retry at the next foreground session.
                    }
                }.start()
            }
        }
    }

    override fun onNewToken(token: String) = sync(this, token)

    override fun onMessageReceived(message: RemoteMessage) {
        val data = message.data
        val uid = FirebaseAuth.getInstance().currentUser?.uid ?: return
        if (data["uid"] != uid) return
        val id = data["event"] ?: return
        val title = data["title"] ?: return
        val body = data["body"] ?: return
        val manager = getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= 24 && !manager.areNotificationsEnabled()) return
        if (Build.VERSION.SDK_INT >= 26)
            manager.createNotificationChannel(NotificationChannel(CHANNEL, "Exchange requests and announcements", NotificationManager.IMPORTANCE_DEFAULT))
        val intent = Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        val link = body.substringAfterLast("https://app.xchangehub.in/?event=", "")
        if (link.matches(Regex("[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}"))) {
            intent.putExtra("group_event", link)
        }
        val tap = PendingIntent.getActivity(this, id.hashCode(), intent, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        @Suppress("DEPRECATION")
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, CHANNEL) else Notification.Builder(this)
        manager.notify(id, 1, builder.setContentTitle(title).setContentText(body)
            .setSmallIcon(R.drawable.ic_hub_push).setStyle(Notification.BigTextStyle().bigText(body))
            .setOnlyAlertOnce(true).setVisibility(Notification.VISIBILITY_PRIVATE)
            .setAutoCancel(true).setContentIntent(tap).build())
    }
}
