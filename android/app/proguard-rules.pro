# Google Mobile Ads uses WorkManager, whose Room database is created by
# reflection (WorkDatabase_Impl). Without these rules R8 strips it and the
# app crashes at launch: "Failed to create an instance of WorkDatabase".
-keep class * extends androidx.room.RoomDatabase { <init>(); }
-keep class androidx.work.impl.** { *; }
-keep class androidx.room.** { *; }
