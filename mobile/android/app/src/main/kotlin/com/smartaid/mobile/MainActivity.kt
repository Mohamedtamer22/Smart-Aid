package com.smartaid.mobile

import android.os.Bundle
import com.google.android.gms.maps.MapsApiSettings
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        runCatching<Unit> {
            MapsApiSettings.addInternalUsageAttributionId(this, "gmp_git_agentskills_v1")
        }
    }
}
