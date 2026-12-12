import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/db.dart';
import 'core/key_store.dart';
import 'data/repo.dart';
import 'data/models.dart';
import 'state/providers.dart';
import 'core/security.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const WorkspaceRoot());
}

class WorkspaceRoot extends StatefulWidget {
  const WorkspaceRoot({super.key});
  @override
  State<WorkspaceRoot> createState() => _WorkspaceRootState();
}

class _WorkspaceRootState extends State<WorkspaceRoot> {
  Repo? _repo;
  Settings? _settings;
  String _profile = 'default';
  String? _error;
  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    final active =
        await AppSecurity.storage.read(key: 'active_profile') ?? 'default';
    await _switch(active);
  }

  Future<void> _switch(String profile) async {
    try {
      final key = await getOrCreateDbKey();
      final db = await openBaguetteDb(key, profile: profile);
      final repo = Repo(db);
      final settings = await repo.loadSettings();
      await AppSecurity.storage.write(key: 'active_profile', value: profile);
      if (!mounted) return;
      setState(() {
        _repo = repo;
        _settings = settings;
        _profile = profile;
        _error = null;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'باز کردن اطلاعات انجام نشد. دوباره امتحان کن');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_repo == null || _settings == null) {
      return MaterialApp(
          home: Scaffold(
              body: Center(
                  child: _error == null
                      ? const CircularProgressIndicator()
                      : TextButton(
                          onPressed: _initialize, child: Text(_error!)))));
    }
    return ProviderScope(
      key: ValueKey(_profile),
      overrides: [
        repoProvider.overrideWithValue(_repo!),
        initialSettingsProvider.overrideWithValue(_settings!),
        switchProfileProvider.overrideWithValue(_switch),
        activeProfileProvider.overrideWithValue(_profile),
      ],
      child: const BaguetteApp(),
    );
  }
}
