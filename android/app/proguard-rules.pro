# Google Mobile Ads uses WorkManager, whose Room database is created by
# reflection (WorkDatabase_Impl). Without these rules R8 strips it and the
# app crashes at launch: "Failed to create an instance of WorkDatabase".
-keep class * extends androidx.room.RoomDatabase { <init>(); }
-keep class androidx.work.impl.** { *; }
-keep class androidx.room.** { *; }

# flutter_local_notifications stores scheduled reminders with Gson, which
# reads generic types by reflection (rules from Gson's Android example).
-keepattributes Signature
-keepattributes *Annotation*
-keep class com.dexterous.** { *; }
-keep class com.google.gson.reflect.TypeToken { *; }
-keep class * extends com.google.gson.reflect.TypeToken
-keep,allowobfuscation,allowshrinking class com.google.gson.reflect.TypeToken
-keep,allowobfuscation,allowshrinking class * extends com.google.gson.reflect.TypeToken
