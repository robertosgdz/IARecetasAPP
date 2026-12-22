import 'dart:async';
import 'package:flutter/material.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../data/database/app_database.dart';

class CookingStepTimer {
  final int totalSeconds;
  final String label;
  int remainingSeconds;
  bool isRunning;
  Timer? _timer;

  CookingStepTimer({
    required this.totalSeconds,
    required this.label,
  })  : remainingSeconds = totalSeconds,
        isRunning = false;

  void start(VoidCallback onTick, VoidCallback onFinished) {
    if (isRunning) return;
    isRunning = true;
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (remainingSeconds > 0) {
        remainingSeconds--;
        onTick();
      } else {
        stop();
        onFinished();
      }
    });
    onTick();
  }

  void pause(VoidCallback onTick) {
    stop();
    onTick();
  }

  void reset(VoidCallback onTick) {
    stop();
    remainingSeconds = totalSeconds;
    onTick();
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    isRunning = false;
  }
}

class CookingModeScreen extends StatefulWidget {
  final RecipeNotesTableData recipe;
  final List<String> steps;
  final List<IngredientsTableData> ingredients;

  const CookingModeScreen({
    super.key,
    required this.recipe,
    required this.steps,
    required this.ingredients,
  });

  @override
  State<CookingModeScreen> createState() => _CookingModeScreenState();
}

class _CookingModeScreenState extends State<CookingModeScreen> {
  late final PageController _pageController;
  int _currentStepIndex = 0;

  // Mapa de temporizadores por cada paso: pasoIndex -> lista de CookingStepTimer
  final Map<int, List<CookingStepTimer>> _stepTimers = {};

  @override
  void initState() {
    super.initState();
    _pageController = PageController();

    // Mantener la pantalla encendida para cocinar sin interrupciones
    try {
      WakelockPlus.enable();
    } catch (_) {
      // Ignorar en plataformas sin soporte
    }

    _initializeTimers();
  }

  @override
  void dispose() {
    // Apagar todos los temporizadores activos
    for (final timers in _stepTimers.values) {
      for (final t in timers) {
        t.stop();
      }
    }

    // Restaurar bloqueo de pantalla normal
    try {
      WakelockPlus.disable();
    } catch (_) {}

    _pageController.dispose();
    super.dispose();
  }

  /// Analiza el texto de cada paso con regex para detectar duraciones
  void _initializeTimers() {
    final regex = RegExp(
      r'(\d+)\s*(minutos?|mins?|segundos?|segs?|horas?|hrs?)',
      caseSensitive: false,
    );

    for (int i = 0; i < widget.steps.length; i++) {
      final stepText = widget.steps[i];
      final matches = regex.allMatches(stepText);
      final timers = <CookingStepTimer>[];

      for (final m in matches) {
        final amount = int.tryParse(m.group(1) ?? '') ?? 0;
        final unit = (m.group(2) ?? '').toLowerCase();

        int seconds = 0;
        if (unit.startsWith('seg')) {
          seconds = amount;
        } else if (unit.startsWith('hor') || unit.startsWith('hr')) {
          seconds = amount * 3600;
        } else {
          seconds = amount * 60; // Minutos por defecto
        }

        if (seconds > 0) {
          timers.add(
            CookingStepTimer(
              totalSeconds: seconds,
              label: '${m.group(1)} ${m.group(2)}',
            ),
          );
        }
      }

      if (timers.isNotEmpty) {
        _stepTimers[i] = timers;
      }
    }
  }

  String _formatDuration(int totalSeconds) {
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;

    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
    }
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  /// Muestra una alerta emergente cuando un temporizador termina
  void _onTimerCompleted(CookingStepTimer timer, int stepIndex) {
    if (!mounted) return;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.alarm_on, size: 48, color: Colors.deepOrange),
        title: const Text('¡Tiempo cumplido!'),
        content: Text(
          'El temporizador de ${timer.label} para el Paso ${stepIndex + 1} ha finalizado.',
          textAlign: TextAlign.center,
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Aceptar'),
          ),
        ],
      ),
    );
  }

  /// Despliega la lista de ingredientes para consultarla sin salir del paso
  void _showIngredientsSheet() {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(Icons.kitchen, color: Colors.deepOrange),
                    const SizedBox(width: 8),
                    Text(
                      'Ingredientes (${widget.ingredients.length})',
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (widget.ingredients.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('No hay ingredientes registrados para esta receta.'),
                  )
                else
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: widget.ingredients.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final ing = widget.ingredients[index];
                        return ListTile(
                          dense: true,
                          title: Text(ing.name, style: const TextStyle(fontWeight: FontWeight.w500)),
                          trailing: Text(
                            ing.quantity,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Colors.deepOrange,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _finishCooking() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.emoji_events, size: 54, color: Colors.amber),
        title: const Text('¡Enhorabuena! 🎉'),
        content: Text(
          'Has completado todos los pasos de "${widget.recipe.title}".\n¡Buen provecho!',
          textAlign: TextAlign.center,
        ),
        actions: [
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx); // Cierra diálogo
              Navigator.pop(context); // Cierra Modo Cocina
            },
            child: const Text('Terminar cocinado'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final totalSteps = widget.steps.length;
    final progress = totalSteps > 0 ? (_currentStepIndex + 1) / totalSteps : 1.0;

    return Scaffold(
      backgroundColor: Colors.grey.shade50,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.close),
          tooltip: 'Salir del modo cocina',
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          widget.recipe.title,
          style: const TextStyle(fontSize: 16),
        ),
        actions: [
          TextButton.icon(
            onPressed: _showIngredientsSheet,
            icon: const Icon(Icons.kitchen_outlined, size: 20),
            label: const Text('Ingredientes'),
          ),
          const SizedBox(width: 8),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(4),
          child: LinearProgressIndicator(
            value: progress,
            backgroundColor: Colors.grey.shade300,
            valueColor: const AlwaysStoppedAnimation<Color>(Colors.deepOrange),
          ),
        ),
      ),
      body: totalSteps == 0
          ? const Center(child: Text('Esta receta no contiene pasos definidos.'))
          : Column(
              children: [
                // Cabecera con número de paso
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.deepOrange.shade100,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          'Paso ${_currentStepIndex + 1} de $totalSteps',
                          style: TextStyle(
                            color: Colors.deepOrange.shade900,
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          const Icon(Icons.lock_clock, size: 16, color: Colors.grey),
                          const SizedBox(width: 4),
                          Text(
                            'Pantalla activa',
                            style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // Deslizador de pasos
                Expanded(
                  child: PageView.builder(
                    controller: _pageController,
                    itemCount: totalSteps,
                    onPageChanged: (index) {
                      setState(() {
                        _currentStepIndex = index;
                      });
                    },
                    itemBuilder: (context, index) {
                      final stepText = widget.steps[index];
                      final timers = _stepTimers[index] ?? [];

                      return SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Tarjeta principal del paso
                            Card(
                              elevation: 1,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(24),
                                child: Text(
                                  stepText,
                                  style: const TextStyle(
                                    fontSize: 22,
                                    height: 1.5,
                                    fontWeight: FontWeight.w500,
                                    color: Colors.black87,
                                  ),
                                ),
                              ),
                            ),

                            // Temporizadores detectados en el paso
                            if (timers.isNotEmpty) ...[
                              const SizedBox(height: 16),
                              ...timers.map((timer) {
                                final isFinished = timer.remainingSeconds == 0;
                                return Card(
                                  color: isFinished
                                      ? Colors.green.shade50
                                      : Colors.deepOrange.shade50,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                    side: BorderSide(
                                      color: isFinished
                                          ? Colors.green.shade300
                                          : Colors.deepOrange.shade200,
                                    ),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 16, vertical: 12),
                                    child: Row(
                                      children: [
                                        Icon(
                                          isFinished
                                              ? Icons.check_circle
                                              : Icons.timer_outlined,
                                          color: isFinished
                                              ? Colors.green.shade700
                                              : Colors.deepOrange,
                                          size: 28,
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                'Temporizador: ${timer.label}',
                                                style: TextStyle(
                                                  fontWeight: FontWeight.w600,
                                                  color: Colors.grey.shade800,
                                                  fontSize: 13,
                                                ),
                                              ),
                                              Text(
                                                _formatDuration(timer.remainingSeconds),
                                                style: TextStyle(
                                                  fontSize: 24,
                                                  fontWeight: FontWeight.bold,
                                                  color: isFinished
                                                      ? Colors.green.shade800
                                                      : Colors.deepOrange.shade900,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        if (!timer.isRunning)
                                          IconButton.filled(
                                            style: IconButton.styleFrom(
                                              backgroundColor: isFinished
                                                  ? Colors.green
                                                  : Colors.deepOrange,
                                            ),
                                            icon: const Icon(Icons.play_arrow),
                                            tooltip: 'Iniciar',
                                            onPressed: () {
                                              timer.start(
                                                () => setState(() {}),
                                                () => _onTimerCompleted(timer, index),
                                              );
                                            },
                                          )
                                        else
                                          IconButton.filled(
                                            style: IconButton.styleFrom(
                                              backgroundColor: Colors.amber.shade800,
                                            ),
                                            icon: const Icon(Icons.pause),
                                            tooltip: 'Pausar',
                                            onPressed: () {
                                              timer.pause(() => setState(() {}));
                                            },
                                          ),
                                        IconButton(
                                          icon: const Icon(Icons.replay),
                                          tooltip: 'Reiniciar',
                                          onPressed: () {
                                            timer.reset(() => setState(() {}));
                                          },
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              }),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
                ),

                // Barra inferior de navegación
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.05),
                        blurRadius: 8,
                        offset: const Offset(0, -2),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      // Botón Anterior
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: _currentStepIndex > 0
                              ? () {
                                  _pageController.previousPage(
                                    duration: const Duration(milliseconds: 300),
                                    curve: Curves.easeInOut,
                                  );
                                }
                              : null,
                          icon: const Icon(Icons.chevron_left),
                          label: const Text('Anterior'),
                        ),
                      ),
                      const SizedBox(width: 12),

                      // Botón Siguiente / Finalizar
                      Expanded(
                        flex: 2,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.deepOrange,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: () {
                            if (_currentStepIndex < totalSteps - 1) {
                              _pageController.nextPage(
                                duration: const Duration(milliseconds: 300),
                                curve: Curves.easeInOut,
                              );
                            } else {
                              _finishCooking();
                            }
                          },
                          icon: Icon(
                            _currentStepIndex < totalSteps - 1
                                ? Icons.chevron_right
                                : Icons.check_circle_outline,
                          ),
                          label: Text(
                            _currentStepIndex < totalSteps - 1
                                ? 'Siguiente'
                                : '¡Finalizar!',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

