# Keep Razorpay, Firebase, and Flutter reflection classes
-keep class com.razorpay.** { *; }
-dontwarn com.razorpay.**
-keep class in.fixkaro.** { *; }
-keepattributes *Annotation*
-keepclassmembers class * {
    @android.webkit.JavascriptInterface <methods>;
}

# ── Release (R8) keep rules. Firebase, Google Maps, image_picker and the Truecaller SDK ship their
# own consumer rules; the lines below are only what those do not cover. Dart code (Dio/http, JSON
# models) is compiled ahead of time and is not touched by R8.

# Readable Crashlytics stack traces (file and line numbers kept, names still shortened)
-keepattributes SourceFile,LineNumberTable
-keep public class * extends java.lang.Exception

# Truecaller: the Flutter plugin talks to the SDK over a method channel and the SDK calls back
# through reflection-based callbacks and parcelable models (the SDK's own rules keep its models;
# this keeps the plugin side and the whole SDK, which is small).
-keep class com.truecallersdk.** { *; }
-keep class com.truecaller.android.sdk.** { *; }
-dontwarn com.truecaller.**

# Flutter's engine references Play Core (deferred components) that this app does not ship
-dontwarn com.google.android.play.core.**

# Geolocator's foreground service is started by class name from the plugin
-keep class com.baseflow.geolocator.** { *; }
