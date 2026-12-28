# Flutter's release builds use this file by itself.

# ONNX Runtime's native code looks its Java classes up by name. Renamed or
# left out, the app crashes as soon as a voice is loaded.
-keep class ai.onnxruntime.** { *; }
