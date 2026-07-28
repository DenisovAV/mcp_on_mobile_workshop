import 'package:flutter/material.dart';

import 'bootstrap.dart';
import 'workshop_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await bootstrapWorkshop();
  runApp(const WorkshopApp());
}

class WorkshopApp extends StatelessWidget {
  const WorkshopApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'MCP on Mobile',
    debugShowCheckedModeBanner: false,
    theme: ThemeData.dark(useMaterial3: true),
    home: const WorkshopScreen(),
  );
}
