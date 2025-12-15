import 'package:flutter/material.dart';
import 'package:drift/drift.dart' as drift;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../main.dart';
import '../database/database.dart';
import '../services/database_service.dart';
import '../services/health_data_service.dart';
import '../services/api_service.dart';
import '../services/native_notify_bridge.dart';
import '../l10n/app_localizations.dart';

// Importamos las otras pantallas para la navegación
import 'dashboard_screen.dart';
import 'analytics_screen.dart';
import 'calendar_screen.dart';
import 'commit_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.settingsTitle),
        backgroundColor: cs.surface,
        elevation: 0,
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16.0),
          children: [
            Text(
              l10n.settingsTitle,
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.bold,
                color: cs.onSurface,
              ),
            ),
            const SizedBox(height: 24),

            // Theme Toggle con API
            Card(
              child: ListTile(
                leading: Icon(Icons.wb_sunny_rounded, color: cs.primary),
                title: Text(l10n.settingsTheme),
                subtitle: Text(l10n.settingsThemeSubtitle),
                trailing: Switch(
                  value: Theme.of(context).brightness == Brightness.dark,
                  onChanged: (value) {
                    final platformBrightness = WidgetsBinding.instance.platformDispatcher.platformBrightness;
                    final current = themeModeNotifier.value;
                    final effectiveIsDark = current == ThemeMode.dark ||
                        (current == ThemeMode.system && platformBrightness == Brightness.dark);

                    // Cambiar tema
                    themeModeNotifier.value = effectiveIsDark ? ThemeMode.light : ThemeMode.dark;

                    // 📡 ENVIAR A VS CODE
                    ApiService.sendUserEvent("PREFERENCE_CHANGE", "Tema cambiado a: ${!effectiveIsDark ? 'DARK' : 'LIGHT'}");
                  },
                ),
              ),
            ),

            const SizedBox(height: 12),

            // Notifications
            Card(
              child: ListTile(
                leading: Icon(Icons.notifications, color: cs.primary),
                title: Text(l10n.settingsNotifications),
                subtitle: Text(l10n.settingsNotificationsSubtitle),
                trailing: const Icon(Icons.arrow_forward_ios),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const NotificationSettingsPage()),
                  );
                },
              ),
            ),

            const SizedBox(height: 12),

            // Language selector con API
            ValueListenableBuilder<Locale?>(
              valueListenable: localeNotifier,
              builder: (context, currentLocale, _) {
                final selected = currentLocale?.languageCode ?? 'system';
                return Card(
                  child: Column(
                    children: [
                      ListTile(
                        leading: Icon(Icons.language, color: cs.primary),
                        title: Text(l10n.settingsLanguage),
                        subtitle: Text(
                          switch (selected) {
                            'es' => l10n.settingsLanguageValueEs,
                            'en' => l10n.settingsLanguageValueEn,
                            _    => l10n.settingsLanguageValueSystem,
                          },
                        ),
                      ),
                      const Divider(height: 0),

                      RadioListTile<String>(
                        value: 'system',
                        groupValue: selected,
                        title: Text(l10n.settingsLanguageValueSystem),
                        onChanged: (_) async {
                          await useSystemLanguage();
                          ApiService.sendUserEvent("PREFERENCE_CHANGE", "Idioma: SISTEMA");
                          if (context.mounted) _ok(context);
                        },
                      ),
                      RadioListTile<String>(
                        value: 'es',
                        groupValue: selected,
                        title: Text(l10n.settingsLanguageValueEs),
                        onChanged: (_) async {
                          await setAppLanguage('es');
                          ApiService.sendUserEvent("PREFERENCE_CHANGE", "Idioma: ESPAÑOL");
                          if (context.mounted) _ok(context);
                        },
                      ),
                      RadioListTile<String>(
                        value: 'en',
                        groupValue: selected,
                        title: Text(l10n.settingsLanguageValueEn),
                        onChanged: (_) async {
                          await setAppLanguage('en');
                          ApiService.sendUserEvent("PREFERENCE_CHANGE", "Idioma: INGLÉS");
                          if (context.mounted) _ok(context);
                        },
                      ),
                    ],
                  ),
                );
              },
            ),

            const SizedBox(height: 24),

            // BOTÓN CERRAR SESIÓN
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red.withOpacity(0.1),
                  foregroundColor: Colors.red,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
                icon: const Icon(Icons.logout),
                label: const Text("Cerrar Sesión"),
                onPressed: () async {
                  final email = FirebaseAuth.instance.currentUser?.email ?? "unknown";

                  // 1. Enviar Log a API
                  await ApiService.sendAuthLog(email, "LOGOUT");

                  // 2. Cerrar sesión Firebase
                  await FirebaseAuth.instance.signOut();

                  // 3. Ir al Home
                  if (context.mounted) {
                    Navigator.of(context).pushNamedAndRemoveUntil('/home', (route) => false);
                  }
                },
              ),
            ),

            // Developer Tools (solo en desarrollo)
            if (!const bool.fromEnvironment('dart.vm.product')) ...[
              const SizedBox(height: 24),
              Text(
                'Developer Tools',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: cs.onSurface.withOpacity(0.7),
                ),
              ),
              const SizedBox(height: 12),
              // Database Viewer
              Card(
                child: ListTile(
                  leading: Icon(Icons.storage, color: cs.primary),
                  title: const Text('Database Viewer'),
                  subtitle: const Text('View and manage local database'),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (context) => const DatabaseViewerScreen()),
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),
              // Insert Test Data
              Card(
                child: ListTile(
                  leading: Icon(Icons.science, color: cs.primary),
                  title: const Text('Insert Test Health Data'),
                  subtitle: const Text('Populate Health Connect with sample data'),
                  onTap: () async {
                    final healthService = HealthDataService();
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Inserting test data...')),
                    );
                    try {
                      await healthService.insertTestHealthData();
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('✅ Test data inserted!'), backgroundColor: Colors.green),
                        );
                      }
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('❌ Error: $e'), backgroundColor: Colors.red),
                        );
                      }
                    }
                  },
                ),
              ),
              const SizedBox(height: 8),
              // Clear Test Data
              Card(
                child: ListTile(
                  leading: const Icon(Icons.delete_outline, color: Colors.red),
                  title: const Text('Clear Test Data'),
                  subtitle: const Text('Remove all test health data'),
                  onTap: () async {
                    final healthService = HealthDataService();
                    await healthService.clearTestHealthData();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('🗑️ Test data cleared'), backgroundColor: Colors.orange),
                      );
                    }
                  },
                ),
              ),
            ],
          ],
        ),
      ),
      bottomNavigationBar: const _SettingsBottomNav(),
    );
  }

  void _ok(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(l10n.languageUpdated)),
    );
  }
}

// ============================================================================
// PANTALLAS AUXILIARES
// ============================================================================

class DatabaseViewerScreen extends StatelessWidget {
  const DatabaseViewerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.dbViewer),
        backgroundColor: cs.surface,
        elevation: 0,
      ),
      body: const DatabaseStatusView(),
    );
  }
}

class DatabaseStatusView extends StatefulWidget {
  const DatabaseStatusView({super.key});

  @override
  State<DatabaseStatusView> createState() => _DatabaseStatusViewState();
}

class _DatabaseStatusViewState extends State<DatabaseStatusView> {
  final dbService = DatabaseService();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(
                    dbService.isInitialized ? Icons.check_circle : Icons.error,
                    color: dbService.isInitialized ? Colors.green : Colors.red,
                  ),
                  const SizedBox(width: 12),
                  const Text("Database Status: Connected"),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class NotificationSettingsPage extends StatefulWidget {
  const NotificationSettingsPage({super.key});

  @override
  State<NotificationSettingsPage> createState() => _NotificationSettingsPageState();
}

class _NotificationSettingsPageState extends State<NotificationSettingsPage> {
  bool _enabled = true;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Notificaciones')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SwitchListTile(
            title: const Text('Activar notificaciones'),
            value: _enabled,
            onChanged: (v) => setState(() => _enabled = v),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: () async {
              await NativeNotifyBridge.showTestNow(
                id: 'test_1',
                title: 'Prueba',
                body: 'Notificación de prueba',
              );
            },
            icon: const Icon(Icons.notifications_active),
            label: const Text('Probar notificación'),
          ),
        ],
      ),
    );
  }
}

class _SettingsBottomNav extends StatefulWidget {
  const _SettingsBottomNav();

  @override
  State<_SettingsBottomNav> createState() => _SettingsBottomNavState();
}

class _SettingsBottomNavState extends State<_SettingsBottomNav> {
  int _currentIndex = 4;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;

    return NavigationBar(
      height: 64,
      backgroundColor: cs.surface,
      indicatorColor: cs.primary.withOpacity(0.14),
      selectedIndex: _currentIndex,
      onDestinationSelected: (int index) {
        setState(() => _currentIndex = index);
        switch (index) {
          case 0:
            Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const DashboardScreen()));
            break;
          case 1:
            Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const AnalyticsScreen()));
            break;
          case 2:
            Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const CalendarScreen()));
            break;
          case 3:
            Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const CommitScreen()));
            break;
          case 4:
            break; // Ya estamos aquí
        }
      },
      destinations: [
        NavigationDestination(icon: const Icon(Icons.favorite_border_rounded), label: l10n.navHealth),
        NavigationDestination(icon: const Icon(Icons.insert_chart_outlined_rounded), label: l10n.navAnalytics),
        NavigationDestination(icon: const Icon(Icons.event_note_rounded), label: l10n.navCalendar),
        NavigationDestination(icon: const Icon(Icons.task_alt_outlined), label: l10n.navCommit),
        NavigationDestination(icon: const Icon(Icons.settings_outlined), label: l10n.navSettings),
      ],
    );
  }
}