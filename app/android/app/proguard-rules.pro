# "Make me" (0.3.1): MediaPipe reads its protobuf-lite options by field name through reflection. R8 renamed or
# removed those fields in release builds ("Field platform_ for ... not found"), so every photo failed.
-keep class com.google.mediapipe.** { *; }
-keep class com.google.protobuf.** { *; }
-keepclassmembers class * extends com.google.protobuf.GeneratedMessageLite { <fields>; }
-dontwarn com.google.mediapipe.**
-dontwarn com.google.protobuf.**
-dontwarn javax.annotation.**
-dontwarn com.google.auto.value.**
# MediaPipe's Graph logs through Flogger, which finds its caller by class name on the stack: renamed Flogger
# classes fail with "no caller found on the stack" and the graph never starts.
-keep class com.google.common.flogger.** { *; }
-dontwarn com.google.common.flogger.**
