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
