# ── Flutter Local Notifications (Gson reflection & scheduled alarm models) ────
-keep class com.dexterous.** { *; }
-keepclassmembers class com.dexterous.** { *; }

# Keep Gson generic type metadata used by flutter_local_notifications
-keepattributes Signature, InnerClasses, EnclosingMethod
-keepattributes *Annotation*
-keep class com.google.gson.reflect.TypeToken { *; }
-keep class * extends com.google.gson.reflect.TypeToken

# ── WebView JavaScript Bridge ─────────────────────────────────────────────────
-keepclassmembers class * {
    @android.webkit.JavascriptInterface <methods>;
}

# ── Flutter Secure Storage / Android Keystore / Tink ──────────────────────────
-keep class com.it_nomads.fluttersecurestorage.** { *; }
-keepclassmembers class com.it_nomads.fluttersecurestorage.** { *; }
-keep class androidx.security.crypto.** { *; }
-keepclassmembers class androidx.security.crypto.** { *; }
-keep class com.google.crypto.tink.** { *; }
-keepclassmembers class com.google.crypto.tink.** { *; }

# ── Shared Preferences ────────────────────────────────────────────────────────
-keep class io.flutter.plugins.sharedpreferences.** { *; }
-keepclassmembers class io.flutter.plugins.sharedpreferences.** { *; }

# ── AndroidX BiometricPrompt / Local Auth ─────────────────────────────────────
-keep class androidx.biometric.** { *; }
-keep class io.flutter.plugins.localauth.** { *; }
