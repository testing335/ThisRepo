package pk.parkncharge.app

import android.app.NotificationChannel
import android.app.NotificationManager
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel("pnc_updates", "Booking and account updates", NotificationManager.IMPORTANCE_DEFAULT)
            channel.description = "Booking, payment and account notifications from Park N Charge"
            getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
        }
    }
}
