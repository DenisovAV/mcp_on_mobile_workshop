import 'package:flutter_gemma_agent/flutter_gemma_agent.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mcp_on_mobile_workshop_app/mcp.dart';

/// The converter is the exhibit of block 2: the single flat list the model
/// reads is not a property of MCP, it is this function. So it is worth pinning
/// down — including how it behaves against a server that returns junk.
void main() {
  test('carries the protocol identity across unchanged', () {
    final skill = mcpToolAsSkill(
      const McpTool(
        name: 'find_session',
        description: 'Look up a session by title.',
        inputSchema: {
          'type': 'object',
          'properties': {
            'title': {'type': 'string', 'description': 'The session title.'},
          },
          'required': ['title'],
        },
      ),
    );

    expect(skill.name, 'find_session');
    expect(skill.description, 'Look up a session by title.');
    // The verb matters: a remote tool is only reachable through run_mcp.
    expect(skill.type, SkillType.mcp);
  });

  test('renders the input schema into instructions the model can follow', () {
    final skill = mcpToolAsSkill(
      const McpTool(
        name: 'find_session',
        description: 'Look up a session.',
        inputSchema: {
          'properties': {
            'title': {'type': 'string', 'description': 'The session title.'},
            'day': {'type': 'integer', 'description': 'Day index.'},
          },
          'required': ['title'],
        },
      ),
    );

    expect(skill.instructions, contains('run_mcp'));
    expect(skill.instructions, contains('toolName: `find_session`'));
    expect(skill.instructions, contains('title (string, required)'));
    expect(skill.instructions, contains('day (integer, optional)'));
  });

  test('a tool with no parameters still says what to pass', () {
    final skill = mcpToolAsSkill(
      const McpTool(
        name: 'list_sessions',
        description: 'List everything.',
        inputSchema: {'type': 'object', 'properties': {}},
      ),
    );

    expect(skill.instructions, contains('pass `{}`'));
  });

  test('a malformed schema degrades instead of throwing', () {
    // Nothing stops a server sending the wrong shapes here, and a bad schema
    // must not take down the connect for every other tool.
    final skill = mcpToolAsSkill(
      const McpTool(
        name: 'odd',
        description: 'Odd one.',
        inputSchema: {'properties': 'not-a-map', 'required': 'not-a-list'},
      ),
    );

    expect(skill.name, 'odd');
    expect(skill.instructions, contains('pass `{}`'));
  });
}
