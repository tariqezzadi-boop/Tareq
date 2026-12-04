# Keep audio_service notification & media session classes intact under R8
-keep class com.ryanheise.audioservice.** { *; }
-dontwarn com.ryanheise.audioservice.**

# Keep Viorik MainActivity & generated R drawable/mipmap references for getIdentifier()
-keep class com.viorik.app.MainActivity { *; }
-keepclassmembers class com.viorik.app.R$drawable {
    public static int ic_stat_viorik;
}
-keepclassmembers class com.viorik.app.R$mipmap {
    public static int ic_launcher;
    public static int ic_launcher_round;
}
