import 'package:flutter_gemma/flutter_gemma.dart';

/// Gemma 4 E2B — 2.4 GB, apache-2.0, native function-call tokens.
const gemma4E2BUrl =
    'https://huggingface.co/litert-community/gemma-4-E2B-it-litert-lm/'
    'resolve/main/gemma-4-E2B-it.litertlm';

/// The context window. **Never drop below 1024:** every `.litertlm` bakes
/// `kv_cache_max_len = 1024`, and a smaller value underflows the native
/// KV-cache resize, killing generation with a cryptic
/// `DYNAMIC_UPDATE_SLICE` / `executor.cc:734` error.
const workshopMaxTokens = 4096;

/// Return the active model, installing it first if this device has none.
///
/// The 2.4 GB download is a **prerequisite, never a live step** — attendees run
/// it at home. On the demo device this returns immediately.
///
/// [supportImage] was on for a planned camera turn. It is off by default now:
/// `AgentSession.ask()` only takes a String, so there is no path for an image
/// into the loop anyway — and asking the runtime for a vision conversation it
/// cannot build is a candidate cause of "Failed to create conversation".
Future<InferenceModel> loadOrInstallModel({
  void Function(int percent)? onProgress,
  bool supportImage = false,
}) async {
  try {
    return await FlutterGemma.getActiveModel(
      maxTokens: workshopMaxTokens,
      supportImage: supportImage,
    );
  } on StateError {
    // No active model on this device yet — first run.
    await FlutterGemma.installModel(
      modelType: ModelType.gemma4,
      fileType: ModelFileType.litertlm,
    ).fromNetwork(gemma4E2BUrl).withProgress(onProgress ?? (_) {}).install();

    return FlutterGemma.getActiveModel(
      maxTokens: workshopMaxTokens,
      supportImage: supportImage,
    );
  }
}
