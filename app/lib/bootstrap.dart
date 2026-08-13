import 'package:flutter_gemma/flutter_gemma.dart';
import 'package:flutter_gemma_agent/flutter_gemma_agent.dart';
import 'package:flutter_gemma_litertlm/flutter_gemma_litertlm.dart';

import 'mcp.dart';

/// Registers the inference engine and the skill executors.
///
/// [mcpExecutor] is what step 3 adds: without it the model can discover an MCP
/// tool but has no verb that runs one.
Future<void> bootstrapWorkshop() {
  // The native LiteRT-LM log is dumped at verbose level; the default is info,
  // so an engine/conversation failure otherwise arrives as a bare exception
  // with the actual cause filtered out.
  FlutterGemma.logLevel = GemmaLogLevel.verbose;

  return FlutterGemma.initialize(
    inferenceEngines: const [LiteRtLmEngine()],
    skillExecutors: <SkillExecutor>[
      TextSkillExecutor(),
      NativeIntentExecutor(),
      mcpExecutor,
    ],
  );
}
