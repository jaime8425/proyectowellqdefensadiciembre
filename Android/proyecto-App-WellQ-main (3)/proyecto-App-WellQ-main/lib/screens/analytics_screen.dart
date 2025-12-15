import 'package:flutter/material.dart';
import 'package:drift/drift.dart' as drift;
import 'package:firebase_auth/firebase_auth.dart'; // Importante para el usuario
import '../database/database.dart';
import '../services/database_service.dart';
import '../widgets/injury_selection_screen.dart';
import '../services/api_service.dart'; // Importante para la API

// Importamos pantallas para la navegación
import 'dashboard_screen.dart';
import 'calendar_screen.dart';
import 'commit_screen.dart';
import 'settings_screen.dart';

class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  Map<String, dynamic>? planData;
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadProgressData();
  }

  Future<void> _loadProgressData() async {
    try {
      final db = DatabaseService().database;
      final data = await db.getTreatmentPlanProgress();

      if (!mounted) return;

      setState(() {
        planData = data;
        isLoading = false;
      });

      // Después de cargar y mostrar los datos locales,
      // sincronizamos el resumen con el backend.
      await _syncAnalyticsWithBackend();
    } catch (e) {
      print('Error loading progress: $e');
      if (mounted) {
        setState(() {
          isLoading = false;
        });
      }
    }
  }

  Future<void> _syncAnalyticsWithBackend() async {
    try {
      // Aseguramos que haya datos de plan
      if (planData == null) {
        print('ℹ️ No hay planData para sincronizar analytics');
        return;
      }

      // 1) Identificar al paciente (usamos el email como patientId)
      final user = FirebaseAuth.instance.currentUser;
      final String? patientEmail = user?.email;

      if (patientEmail == null || patientEmail.isEmpty) {
        print('⚠️ No se encontró email del paciente, no se envían analytics');
        return;
      }

      // 2) Obtener estadísticas de rutina (semanas, compromiso)
      final routineStats = await _getRoutineStats();
      final int consecutiveWeeks =
          (routineStats['consecutiveWeeks'] as int?) ?? 0;
      final String commitmentRaw =
          (routineStats['commitment'] as String?) ?? 'Low';

      // 3) Extraer sesiones del plan actual
      final int totalSessions =
          (planData!['totalSessions'] as int?) ?? 0;
      final int completedSessions =
          (planData!['completedSessions'] as int?) ?? 0;

      // 4) Armar el cuerpo que espera tu backend
      final Map<String, dynamic> payload = {
        "totalSessions": totalSessions,
        "completedSessions": completedSessions,
        "consecutiveWeeks": consecutiveWeeks,
        "trainingCommitment": commitmentRaw.toLowerCase(), // low/medium/high
      };

      print('📊 Sync Analytics -> $patientEmail : $payload');

      // 5) Enviar al backend
      final ok = await ApiService.sendAnalytics(patientEmail, payload);

      if (ok) {
        print('✅ Analytics sincronizado correctamente para $patientEmail');
      } else {
        print('❌ Falló la sincronización de analytics para $patientEmail');
      }
    } catch (e) {
      print('❌ Error en _syncAnalyticsWithBackend: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    if (isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    // Si no hay plan, redirigir a selección
    if (planData == null || !planData!['hasPlan']) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const InjurySelectionScreen()),
        );
      });
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Analytics'),
        automaticallyImplyLeading: false,
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _loadProgressData,
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            children: [
              Text(
                'Hi, Patient',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                  color: cs.onSurface,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 24),

              // Tarjeta de Progreso
              TrainingProgressCardGreen(
                progress: (planData!['progress'] as num).toDouble(),
                sessionsDone: planData!['completedSessions'] as int,
                sessionsTotal: planData!['totalSessions'] as int,
                injuryName: planData!['injuryName'] as String,
                onRefresh: _loadProgressData,
              ),

              const SizedBox(height: 28),
              const SectionHeader(overline: 'NEXT WORKOUT'),
              const SizedBox(height: 12),

              // Tarjeta Siguiente Entrenamiento (Naranja)
              NextWorkoutTileOrange(
                onTap: () async {
                  final injuryType = planData!['injuryType'] as String;
                  final injuryName = planData!['injuryName'] as String;
                  final plan = planData!['plan'];

                  // Navegar a la lista de ejercicios
                  await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ExerciseListScreen(
                        category: injuryType,
                        categoryName: injuryName,
                        treatmentPlanId: plan.id,
                      ),
                    ),
                  );
                  _loadProgressData();
                },
              ),

              const SizedBox(height: 12),

              // Ver otras opciones (Categorías)
              TextButton.icon(
                onPressed: () async {
                  final plan = planData!['plan'];
                  await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => TreatmentCategoriesScreen(
                        treatmentPlanId: plan.id,
                      ),
                    ),
                  );
                  _loadProgressData();
                },
                icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                label: const Text('See other workout options'),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                ),
              ),

              const SizedBox(height: 12),
              Divider(color: cs.outlineVariant, thickness: 1),
              const SizedBox(height: 12),
              const SectionHeader(overline: 'YOUR ROUTINE'),
              const SizedBox(height: 16),

              // Estadísticas
              FutureBuilder<Map<String, dynamic>>(
                future: _getRoutineStats(),
                builder: (context, snapshot) {
                  if (!snapshot.hasData) {
                    return const SizedBox(
                      height: 100,
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  final stats = snapshot.data!;
                  return Row(
                    children: [
                      Expanded(
                        child: RoutineStatCardGradient(
                          icon: Icons.local_fire_department_rounded,
                          title: '${stats['consecutiveWeeks']}',
                          subtitle: 'Consecutive\ntraining weeks',
                          gradient: const [Color(0xFF14B8A6), Color(0xFF06B6D4)],
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: RoutineStatCardGradient(
                          icon: Icons.trending_down_rounded,
                          title: stats['commitment'],
                          subtitle: 'Training\ncommitment',
                          gradient: const [Color(0xFFF59E0B), Color(0xFFEA580C)],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: const _AnalyticsBottomNav(),
    );
  }

  Future<Map<String, dynamic>> _getRoutineStats() async {
    try {
      final db = DatabaseService().database;
      final plan = await db.getActiveTreatmentPlan();
      if (plan == null) return {'consecutiveWeeks': 0, 'commitment': 'Low'};
      final sessions = await db.getWorkoutSessionsByPlan(plan.id);
      return {
        'consecutiveWeeks': sessions.length ~/ 3,
        'commitment': sessions.length > 5 ? 'High' : 'Medium',
      };
    } catch (e) {
      return {'consecutiveWeeks': 0, 'commitment': 'Low'};
    }
  }
}

// ======================= TREATMENT CATEGORIES =======================

class TreatmentCategoriesScreen extends StatelessWidget {
  final int treatmentPlanId;

  const TreatmentCategoriesScreen({
    super.key,
    required this.treatmentPlanId,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Treatment Categories'),
        backgroundColor: cs.surface,
        elevation: 0,
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              'Recovery Program',
              style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: cs.onSurface),
            ),
            const SizedBox(height: 8),
            Text(
              'Therapeutic exercises for rehabilitation',
              style: TextStyle(fontSize: 15, color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: 28),

            WorkoutSplitCard(
              letter: 'A',
              title: 'Ligament Tear',
              subtitle: '7 recovery exercises',
              color: const Color(0xFFF59E0B),
              onTap: () => _navToExerciseList(context, 'A', 'Ligament Tear'),
            ),
            const SizedBox(height: 14),

            WorkoutSplitCard(
              letter: 'B',
              title: 'Rotator Cuff Issues',
              subtitle: '7 recovery exercises',
              color: const Color(0xFF3B82F6),
              onTap: () => _navToExerciseList(context, 'B', 'Rotator Cuff Issues'),
            ),
            const SizedBox(height: 14),

            WorkoutSplitCard(
              letter: 'C',
              title: 'Tendinitis',
              subtitle: '7 recovery exercises',
              color: const Color(0xFF14B8A6),
              onTap: () => _navToExerciseList(context, 'C', 'Tendinitis'),
            ),
          ],
        ),
      ),
    );
  }

  void _navToExerciseList(BuildContext context, String cat, String name) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ExerciseListScreen(
          category: cat,
          categoryName: name,
          treatmentPlanId: treatmentPlanId,
        ),
      ),
    );
  }
}

// ======================= EXERCISE LIST & DETAILS =======================

class ExerciseListScreen extends StatefulWidget {
  final String category;
  final String categoryName;
  final int treatmentPlanId;

  const ExerciseListScreen({
    super.key,
    required this.category,
    required this.categoryName,
    required this.treatmentPlanId,
  });

  @override
  State<ExerciseListScreen> createState() => _ExerciseListScreenState();
}

class _ExerciseListScreenState extends State<ExerciseListScreen> {
  late List<Map<String, dynamic>> exercises;
  int nextSessionNumber = 1;

  bool get allCompleted => exercises.every((e) => e['completed'] == true);

  @override
  void initState() {
    super.initState();
    exercises = _getExercisesForCategory(widget.category);
    _loadSession();
  }

  Future<void> _loadSession() async {
    final db = DatabaseService().database;
    final num = await db.getNextSessionNumber(widget.treatmentPlanId);
    if (mounted) setState(() => nextSessionNumber = num);
  }

  List<Map<String, dynamic>> _getExercisesForCategory(String category) {
    switch (category) {
      case 'A':
        return [
          {
            'name': 'Gentle knee mobilization',
            'description': 'Controlled flexion and extension',
            'duration': '3 sets x 10 reps',
            'completed': false,
            'instructions': ['Sit on a chair', 'Slowly bend knee', 'Hold for 2s', 'Return'],
            'tips': ['Do not force if pain occurs', 'Breathe naturally'],
          },
          {
            'name': 'Isometric quadriceps',
            'description': 'Contraction without movement',
            'duration': '3 sets x 15 sec',
            'completed': false,
            'instructions': ['Sit leg extended', 'Place towel under knee', 'Press down', 'Hold 15s'],
            'tips': ['Keep toes pointing up', 'Knee should be straight'],
          },
          {
            'name': 'Straight leg raise',
            'description': 'Leg raise lying down',
            'duration': '3 sets x 10 reps',
            'completed': false,
            'instructions': ['Lie on back', 'One leg bent', 'Lift straight leg', 'Lower slowly'],
            'tips': ['Do not arch back'],
          },
          {
            'name': 'Glute bridge',
            'description': 'Hip lift',
            'duration': '3 sets x 12 reps',
            'completed': false,
            'instructions': ['Lie on back', 'Knees bent', 'Lift hips', 'Squeeze glutes'],
            'tips': ['Keep core engaged'],
          },
        ];
      case 'B':
        return [
          {
            'name': 'Codman pendulum',
            'description': 'Passive shoulder swing',
            'duration': '3 sets x 1 min',
            'completed': false,
            'instructions': ['Lean forward', 'Let arm hang', 'Swing gently in circles'],
            'tips': ['Relax shoulder completely'],
          },
          {
            'name': 'External rotation',
            'description': 'With elastic band',
            'duration': '3 sets x 15 reps',
            'completed': false,
            'instructions': ['Elbow at 90°', 'Rotate forearm outward', 'Return slowly'],
            'tips': ['Keep elbow tucked to side'],
          },
          {
            'name': 'Front raise',
            'description': 'Anterior deltoid',
            'duration': '3 sets x 12 reps',
            'completed': false,
            'instructions': ['Stand straight', 'Lift arm forward to shoulder height'],
            'tips': ['Do not swing the weight'],
          },
        ];
      case 'C':
        return [
          {
            'name': 'Ice massage',
            'description': 'Local anti-inflammatory',
            'duration': '10 min',
            'completed': false,
            'instructions': ['Apply ice in circular motion', 'Continue until numb'],
            'tips': ['Keep moving to avoid frostbite'],
          },
          {
            'name': 'Eccentric stretch',
            'description': 'Heel drops',
            'duration': '3 sets x 15 reps',
            'completed': false,
            'instructions': ['Stand on step', 'Lower heel slowly', 'Rise with both feet'],
            'tips': ['Focus on the lowering phase'],
          },
        ];
      default:
        return [];
    }
  }

  Future<void> _saveWorkoutSession(Map<String, dynamic> data) async {
    // 1. Guardar Localmente
    final db = DatabaseService().database;
    await db.insertWorkoutSession(
      treatmentPlanId: widget.treatmentPlanId,
      category: widget.category,
      categoryName: widget.categoryName,
      sessionNumber: nextSessionNumber,
      painLevel: data['pain'].round(),
      stiffness: data['stiffness'].round(),
      notes: data['notes'],
      completedAt: DateTime.now(),
    );

    // 2. Calcular porcentaje
    final double progressPercent = (nextSessionNumber / 12.0) * 100;

    // 3. Enviar a la API
    await ApiService.sendWorkoutSession({
      "planId": widget.treatmentPlanId,
      "category": widget.categoryName,
      "session": nextSessionNumber,
      "totalSessions": 12,
      "progress": "${progressPercent.toStringAsFixed(1)}%",
      "painLevel": data['pain'].round(),
      "stiffness": data['stiffness'].round(),
      "notes": data['notes'],
      "timestamp": DateTime.now().toUtc().toIso8601String(),
    });

    // 4. Lógica de ALERTA DE DOLOR ALTO
    final pain = data['pain'].round();
    if (pain >= 7) {
      print("⚠️ Dolor alto detectado ($pain/10). Enviando alerta...");

      final user = FirebaseAuth.instance.currentUser;
      final patientEmail = user?.email ?? "demo@wellq.com";

      await ApiService.sendMedicalAlert({
        "patientId": patientEmail,
        "type": "HIGH_PAIN",
        "severity": "high",
        "message": "Paciente reportó dolor nivel $pain durante sesión ${widget.categoryName}",
        "timestamp": DateTime.now().toUtc().toIso8601String(),
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('⚠️ Alerta enviada a tu doctor por dolor alto'),
            backgroundColor: Colors.orange,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.categoryName),
        backgroundColor: cs.surface,
        elevation: 0,
      ),
      body: Column(
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Session $nextSessionNumber',
                      style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Complete all exercises',
                      style: TextStyle(color: cs.onSurfaceVariant),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: cs.primaryContainer,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '${exercises.where((e) => e['completed']).length}/${exercises.length}',
                    style: TextStyle(fontWeight: FontWeight.bold, color: cs.onPrimaryContainer),
                  ),
                ),
              ],
            ),
          ),

          // Lista de Ejercicios
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              itemCount: exercises.length,
              itemBuilder: (_, i) {
                final ex = exercises[i];
                return ExerciseItem(
                  index: i + 1,
                  name: ex['name'],
                  description: ex['description'],
                  duration: ex['duration'],
                  completed: ex['completed'],
                  onChanged: (val) {
                    setState(() {
                      ex['completed'] = val ?? false;
                    });
                  },
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ExerciseDetailScreen(
                          name: ex['name'],
                          description: ex['description'],
                          duration: ex['duration'],
                          instructions: List<String>.from(ex['instructions']),
                          tips: List<String>.from(ex['tips']),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),

          // Botón Completar
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: cs.surface,
              boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 10)],
            ),
            child: SizedBox(
              width: double.infinity,
              height: 56,
              child: FilledButton.icon(
                onPressed: allCompleted
                    ? () async {
                  final result = await showDialog<Map<String, dynamic>>(
                    context: context,
                    builder: (_) => const WorkoutCheckInDialog(),
                  );
                  if (result != null && context.mounted) {
                    await _saveWorkoutSession(result);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Session saved!'), backgroundColor: Colors.green),
                    );
                    Navigator.pop(context);
                  }
                }
                    : null,
                icon: const Icon(Icons.check_circle_rounded),
                label: Text(allCompleted ? 'Complete Session' : 'Finish exercises first'),
                style: FilledButton.styleFrom(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ======================= WIDGETS DE APOYO (Training Card, Tile, etc.) =======================

class TrainingProgressCardGreen extends StatelessWidget {
  final double progress;
  final int sessionsDone;
  final int sessionsTotal;
  final String injuryName;
  final VoidCallback? onRefresh;

  const TrainingProgressCardGreen({
    super.key,
    required this.progress,
    required this.sessionsDone,
    required this.sessionsTotal,
    required this.injuryName,
    this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Color(0xFF14B8A6), Color(0xFF06B6D4)]),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(injuryName, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          Text('${(progress * 100).round()}%', style: const TextStyle(color: Colors.white, fontSize: 48, fontWeight: FontWeight.bold)),
          LinearProgressIndicator(value: progress, backgroundColor: Colors.white24, color: Colors.white),
          const SizedBox(height: 10),
          Text('$sessionsDone/$sessionsTotal Sessions', style: const TextStyle(color: Colors.white)),
        ],
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  final String overline;
  const SectionHeader({super.key, required this.overline});
  @override
  Widget build(BuildContext context) {
    return Text(overline, style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.bold));
  }
}

class NextWorkoutTileOrange extends StatelessWidget {
  final VoidCallback onTap;
  const NextWorkoutTileOrange({super.key, required this.onTap});
  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.orange,
          borderRadius: BorderRadius.circular(20),
        ),
        child: const Row(
          children: [
            Icon(Icons.fitness_center, color: Colors.white),
            SizedBox(width: 16),
            Text('Open my workout', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }
}

class RoutineStatCardGradient extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final List<Color> gradient;

  const RoutineStatCardGradient({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.gradient,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: gradient),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          Icon(icon, color: Colors.white, size: 30),
          const SizedBox(height: 8),
          Text(title, style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold)),
          Text(subtitle, style: const TextStyle(color: Colors.white70, fontSize: 12), textAlign: TextAlign.center),
        ],
      ),
    );
  }
}

class WorkoutSplitCard extends StatelessWidget {
  final String letter;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;

  const WorkoutSplitCard({
    super.key,
    required this.letter,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cs.outlineVariant),
        boxShadow: [BoxShadow(color: color.withOpacity(0.1), blurRadius: 8, offset: const Offset(0, 4))],
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.all(16),
        leading: Container(
          width: 50,
          height: 50,
          decoration: BoxDecoration(
            color: color.withOpacity(0.15),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Center(
            child: Text(letter, style: TextStyle(color: color, fontSize: 20, fontWeight: FontWeight.bold)),
          ),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.arrow_forward_ios, size: 16),
        onTap: onTap,
      ),
    );
  }
}

class ExerciseItem extends StatelessWidget {
  final int index;
  final String name;
  final String description;
  final String duration;
  final bool completed;
  final ValueChanged<bool?> onChanged;
  final VoidCallback onTap;

  const ExerciseItem({
    super.key,
    required this.index,
    required this.name,
    required this.description,
    required this.duration,
    required this.completed,
    required this.onChanged,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: completed ? cs.primary : cs.outlineVariant),
      ),
      child: ListTile(
        onTap: onTap,
        leading: CircleAvatar(
          backgroundColor: completed ? cs.primary : cs.surfaceContainerHighest,
          foregroundColor: completed ? cs.onPrimary : cs.onSurfaceVariant,
          child: Text('$index'),
        ),
        title: Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text('$description\n$duration'),
        isThreeLine: true,
        trailing: Checkbox(
          value: completed,
          onChanged: onChanged,
          activeColor: cs.primary,
        ),
      ),
    );
  }
}

class ExerciseDetailScreen extends StatelessWidget {
  final String name;
  final String description;
  final String duration;
  final List<String> instructions;
  final List<String> tips;

  const ExerciseDetailScreen({
    super.key,
    required this.name,
    required this.description,
    required this.duration,
    required this.instructions,
    required this.tips,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Instructions')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(name, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text(description, style: const TextStyle(fontSize: 16)),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.blue.withOpacity(0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(children: [const Icon(Icons.timer), const SizedBox(width: 10), Text(duration)]),
          ),
          const SizedBox(height: 24),
          const Text('Steps:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
          const SizedBox(height: 8),
          ...instructions.map((i) => ListTile(
            leading: const Icon(Icons.circle, size: 8),
            title: Text(i),
            dense: true,
          )),
          const SizedBox(height: 24),
          const Text('Safety Tips:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Colors.red)),
          const SizedBox(height: 8),
          ...tips.map((t) => ListTile(
            leading: const Icon(Icons.warning_amber, color: Colors.red),
            title: Text(t),
            dense: true,
          )),
        ],
      ),
    );
  }
}

class WorkoutCheckInDialog extends StatefulWidget {
  const WorkoutCheckInDialog({super.key});

  @override
  State<WorkoutCheckInDialog> createState() => _WorkoutCheckInDialogState();
}

class _WorkoutCheckInDialogState extends State<WorkoutCheckInDialog> {
  double pain = 2;
  double stiffness = 2;
  final notes = TextEditingController();

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Session Check-in'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('How was your pain level?'),
            Slider(
              value: pain,
              min: 0,
              max: 10,
              divisions: 10,
              label: pain.round().toString(),
              onChanged: (v) => setState(() => pain = v),
            ),
            const SizedBox(height: 16),
            const Text('How stiff do you feel?'),
            Slider(
              value: stiffness,
              min: 0,
              max: 10,
              divisions: 10,
              label: stiffness.round().toString(),
              onChanged: (v) => setState(() => stiffness = v),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: notes,
              decoration: const InputDecoration(
                labelText: 'Notes (optional)',
                border: OutlineInputBorder(),
              ),
              maxLines: 2,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            Navigator.pop(context, {
              'pain': pain,
              'stiffness': stiffness,
              'notes': notes.text,
            });
          },
          child: const Text('Save & Finish'),
        ),
      ],
    );
  }
}

// ======================= BOTTOM NAV =======================
class _AnalyticsBottomNav extends StatefulWidget {
  const _AnalyticsBottomNav();

  @override
  State<_AnalyticsBottomNav> createState() => _AnalyticsBottomNavState();
}

class _AnalyticsBottomNavState extends State<_AnalyticsBottomNav> {
  int _currentIndex = 1;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return NavigationBar(
      height: 70,
      backgroundColor: cs.surface,
      indicatorColor: cs.primaryContainer,
      selectedIndex: _currentIndex,
      onDestinationSelected: (index) {
        setState(() => _currentIndex = index);
        switch (index) {
          case 0:
            Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const DashboardScreen()));
            break;
          case 1:
            break;
          case 2:
            Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const CalendarScreen()));
            break;
          case 3:
            Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const CommitScreen()));
            break;
          case 4:
            Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const SettingsScreen()));
            break;
        }
      },
      destinations: const [
        NavigationDestination(icon: Icon(Icons.favorite_border_rounded), label: 'Health'),
        NavigationDestination(icon: Icon(Icons.analytics_outlined), label: 'Analytics'),
        NavigationDestination(icon: Icon(Icons.calendar_today_rounded), label: 'Calendar'),
        NavigationDestination(icon: Icon(Icons.task_alt_outlined), label: 'Commit'),
        NavigationDestination(icon: Icon(Icons.settings_outlined), label: 'Settings'),
      ],
    );
  }
}