# Keep Razorpay, Firebase, and Flutter reflection classes
-keep class com.razorpay.** { *; }
-dontwarn com.razorpay.**
-keep class in.fixkaro.** { *; }
-keepattributes *Annotation*
-keepclassmembers class * {
    @android.webkit.JavascriptInterface <methods>;
}
