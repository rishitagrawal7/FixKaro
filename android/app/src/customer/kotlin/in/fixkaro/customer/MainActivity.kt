package `in`.fixkaro.customer

import io.flutter.embedding.android.FlutterActivityLaunchConfigs.BackgroundMode
import io.flutter.embedding.android.FlutterFragmentActivity

// The Truecaller SDK needs a FragmentActivity, and shows its consent screen over a transparent background
class MainActivity : FlutterFragmentActivity() {
    override fun getBackgroundMode(): BackgroundMode = BackgroundMode.transparent
}
