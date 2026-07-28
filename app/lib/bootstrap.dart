import 'package:flutter_gemma/flutter_gemma.dart';
import 'package:flutter_gemma_agent/flutter_gemma_agent.dart';
import 'package:flutter_gemma_litertlm/flutter_gemma_litertlm.dart';

/// Registers the inference engine and the skill executors.
///
/// Note what is missing: [McpSkillExecutor]. Wiring MCP up is what the workshop
/// does live — this file is deliberately the "before" state.
Future<void> bootstrapWorkshop() {
  return FlutterGemma.initialize(
    inferenceEngines: const [LiteRtLmEngine()],
    skillExecutors: <SkillExecutor>[
      TextSkillExecutor(),
      NativeIntentExecutor(),
    ],
  );
}
