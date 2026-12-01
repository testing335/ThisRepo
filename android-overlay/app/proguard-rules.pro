# Flutter/plugin consumer rules are supplied by their Android libraries.
# Preserve MapLibre Native and JNI bindings in release builds.
-keep class org.maplibre.android.** { *; }
-keepclassmembers class org.maplibre.android.** { *; }
-keep class com.maplibre.native.** { *; }
-keepclassmembers class com.maplibre.native.** { *; }
-keepclasseswithmembernames class * {
    native <methods>;
}
