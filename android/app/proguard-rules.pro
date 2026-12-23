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

# SQLCipher (encrypted on-device SQLite database)
-keep class net.sqlcipher.** { *; }
-keep class net.sqlcipher.database.** { *; }

