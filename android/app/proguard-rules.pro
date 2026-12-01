# Flutter embedding & plugin keep rules for R8 minification
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.plugins.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class com.pvkarthikk.galaxy_mutate.MainActivity { *; }
-keep class androidx.core.content.FileProvider { *; }
-dontwarn io.flutter.embedding.**
