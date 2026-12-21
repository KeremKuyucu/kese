# Kese – Flutter ProGuard / R8 Rules
# Tailored for Drift/SQLite3 FFI, Supabase, App Links, Dynamic Color, and File Picker.

# Flutter wrapper classes
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }

# Supabase / GoTrue / OkHttp / Okio
-keep class io.supabase.** { *; }
-keep class okhttp3.** { *; }
-keep interface okhttp3.** { *; }
-dontwarn okhttp3.**
-dontwarn okio.**

# OAuth deep links (app_links), Material You (dynamic_color), File Picker
-keep class com.llfbandit.app_links.** { *; }
-keep class io.material.plugins.dynamic_color.** { *; }
-keep class com.mr.flutter.plugin.filepicker.** { *; }

# AndroidX Startup (required for plugin initialization)
-keep class * extends androidx.startup.Initializer { *; }
-keep class androidx.startup.InitializationProvider { *; }

# Drift / SQLite3 native FFI bindings & annotations
-keepattributes *Annotation*
-keepclasseswithmembernames class * {
    native <methods>;
}

# Suppress harmless warnings from transitive libraries
-dontwarn com.google.android.play.core.**
-dontwarn org.bouncycastle.**
-dontwarn org.conscrypt.**
-dontwarn org.openjsse.**
-dontwarn javax.annotation.**
-dontwarn org.checkerframework.**
-dontwarn com.google.errorprone.annotations.**
-dontwarn kotlin.reflect.**
