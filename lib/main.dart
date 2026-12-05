import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:kinetic_notes/database/database_helper.dart';
import 'package:kinetic_notes/providers/checklist_provider.dart';
import 'package:kinetic_notes/providers/folder_provider.dart';
import 'package:kinetic_notes/providers/link_provider.dart';
import 'package:kinetic_notes/providers/note_provider.dart';
import 'package:kinetic_notes/providers/tag_provider.dart';
import 'package:kinetic_notes/providers/theme_provider.dart';
import 'package:kinetic_notes/providers/version_provider.dart';
import 'package:kinetic_notes/screens/home_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await DatabaseHelper.instance.database;

  runApp(const KineticNotesApp());
}


/// Root widget configuring providers, reactive themes, and the navigation root.
class KineticNotesApp extends StatelessWidget {
  const KineticNotesApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(create: (_) => FolderProvider()),
        ChangeNotifierProvider(create: (_) => NoteProvider()),
        ChangeNotifierProvider(create: (_) => TagProvider()),
        ChangeNotifierProvider(create: (_) => LinkProvider()),
        ChangeNotifierProvider(create: (_) => VersionProvider()),
        ChangeNotifierProvider(create: (_) => ChecklistProvider()),
      ],
      child: Consumer<ThemeProvider>(
        builder: (context, themeProvider, _) {
          return MaterialApp(
            title: 'Kinetic Notes',
            debugShowCheckedModeBanner: false,
            theme: themeProvider.lightTheme,
            darkTheme: themeProvider.darkTheme,
            themeMode: themeProvider.themeMode,
            home: const HomeScreen(),
          );
        },
      ),
    );
  }
}
