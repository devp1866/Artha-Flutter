# ProGuard rules for Artha

# Gson (used by flutter_local_notifications for scheduling)
# Gson uses generic type information stored in a class file when working with fields. 
# R8/Proguard removes such information by default, which causes "Missing type parameter" crashes.
-keepattributes Signature
-keepattributes *Annotation*

-keep class com.google.gson.reflect.TypeToken { *; }
-keep class * extends com.google.gson.reflect.TypeToken

# Keep flutter_local_notifications classes
-keep class com.dexterous.flutterlocalnotifications.** { *; }

# Keep home screen widget providers and remote views
-keep class com.artha.app.** { *; }
-keep class * extends android.appwidget.AppWidgetProvider { *; }
-keep class es.antonborri.home_widget.** { *; }

# Google ML Kit Text Recognition (on-device OCR)
-dontwarn com.google.mlkit.**
-keep class com.google.mlkit.** { *; }
-keep class com.google.android.gms.internal.mlkit_vision_text_common.** { *; }

# SQLCipher 4 (net.zetetic:sqlcipher-android bundled by sqflite_sqlcipher 3.4.x)
-keep class net.zetetic.** { *; }
-keep class net.zetetic.database.sqlcipher.** { *; }
-keep class com.davidmartos96.sqflite_sqlcipher.** { *; }
-keep class androidx.sqlite.** { *; }

# BiometricPrompt (local_auth) & secure storage
-keep class androidx.biometric.** { *; }
-keep class com.it_nomads.fluttersecurestorage.** { *; }

# WorkManager / Room / App Startup (AGP 9 R8 strips WorkDatabase_Impl.<init>()
# otherwise, crashing inside InitializationProvider before Flutter boots)
-keep class androidx.work.impl.WorkDatabase { *; }
-keep class androidx.work.impl.WorkDatabase_Impl { *; }
-keep class * extends androidx.room.RoomDatabase {
    <init>();
    *;
}
-keep class * extends androidx.work.InputMerger {
    <init>();
}
-keep class * extends androidx.startup.Initializer {
    <init>();
}

