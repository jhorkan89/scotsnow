# Keep WorkManager, Room generated *_Impl classes, and App Startup initializers
-keep class androidx.work.** { *; }
-keep class * extends androidx.work.ListenableWorker {
    public <init>(...);
}
-keep class * extends androidx.work.Worker {
    public <init>(...);
}

-keep class androidx.room.RoomDatabase { *; }
-keep class * extends androidx.room.RoomDatabase { *; }
-keep class **.*_Impl { *; }

-keep class androidx.startup.** { *; }
-keep class * extends androidx.startup.Initializer { *; }

# Keep ScotSnow native Worker, Receivers, and AppWidgetProvider
-keep class uk.co.scotsnow.scotsnow.ScotSnowAlertWorker { *; }
-keep class uk.co.scotsnow.scotsnow.ScotSnowAlertReceiver { *; }
-keep class uk.co.scotsnow.scotsnow.ScotSnowWidgetProvider { *; }
