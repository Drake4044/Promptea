import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/providers.dart';
import '../theme/app_theme.dart';
import 'dialogs.dart';
import 'generator_screen.dart';
import 'project_drawer.dart';
import 'task_editor_screen.dart';
import 'tasks_view.dart';
import 'tutorial.dart';
import 'widgets.dart';

/// Pantalla principal: menú lateral de proyectos + tareas del proyecto
/// abierto + barra con "Nueva tarea" y "Generar prompt".
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  final _menuKey = GlobalKey();
  final _listKey = GlobalKey();
  final _nextKey = GlobalKey();
  final _addKey = GlobalKey();
  final _generateKey = GlobalKey();
  bool _showTutorial = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeStartTutorial());
  }

  Future<void> _maybeStartTutorial() async {
    if (await tutorialSeen()) return;
    await _startTutorial();
  }

  /// Si no hay proyectos, crea el de ejemplo y arranca el tutorial.
  Future<void> _startTutorial() async {
    final store = ref.read(storeProvider);
    if (store == null) return;
    final projects = await ref.read(projectsProvider.future);
    if (projects.isEmpty) {
      final id = await createSampleProject(store);
      ref.read(selectedProjectIdProvider.notifier).select(id);
    }
    // Dejamos que se dibujen las tareas antes de señalarlas.
    await Future<void>.delayed(const Duration(milliseconds: 700));
    if (mounted) setState(() => _showTutorial = true);
  }

  Future<void> _finishTutorial() async {
    setState(() => _showTutorial = false);
    await markTutorialSeen();
  }

  Future<void> _createProject() async {
    final store = ref.read(storeProvider);
    final count = ref.read(projectsProvider).value?.length ?? 0;
    final p = await showProjectDialog(context, nextOrder: count);
    if (p == null || store == null) return;
    await store.saveProject(p);
    ref.read(selectedProjectIdProvider.notifier).select(p.id);
  }

  @override
  Widget build(BuildContext context) {
    final project = ref.watch(currentProjectProvider);
    final projectsLoading = ref.watch(projectsProvider).isLoading;
    final width = MediaQuery.sizeOf(context).width;

    final steps = [
      TutorialStep(
        target: _menuKey,
        title: 'Tus proyectos',
        text: 'Tocá acá o deslizá desde el borde izquierdo para abrir el menú '
            'y cambiar de proyecto. Cada proyecto tiene sus propias tareas.',
      ),
      TutorialStep(
        target: _listKey,
        title: 'Tus tareas',
        text: 'Las generales agrupan subtareas: tocalas para desplegarlas. '
            'Mantené apretado para reordenar. Deslizá a la derecha para '
            'completar y a la izquierda para borrar.',
      ),
      TutorialStep(
        target: _addKey,
        title: 'Creá una tarea',
        text: 'Elegí si es un Cambio o un Error. Cada tipo te pide solo lo '
            'justo, con ejemplos, y ves en vivo cómo queda en el prompt.',
      ),
      TutorialStep(
        target: _nextKey,
        title: '¿Qué sigo?',
        text: 'Te lleva directo a la próxima tarea pendiente, en tu orden.',
      ),
      TutorialStep(
        target: _generateKey,
        title: 'Generá el prompt',
        text: 'Elegí tareas y la app arma el prompt con tu plantilla. '
            'Copialo y pegalo en el chat con Claude. ¡Listo!',
      ),
    ];

    return Stack(
      children: [
        Scaffold(
          key: _scaffoldKey,
          drawer: ProjectDrawer(onShowTutorial: _startTutorial),
          // Zona más ancha para abrir el menú deslizando desde el borde.
          drawerEdgeDragWidth: width < 600 ? 48 : null,
          appBar: AppBar(
            leading: IconButton(
              key: _menuKey,
              tooltip: 'Proyectos',
              icon: const Icon(Icons.menu_rounded),
              onPressed: () => _scaffoldKey.currentState?.openDrawer(),
            ),
            title: AnimatedSwitcher(
              duration: AppDurations.normal,
              transitionBuilder: (child, anim) => FadeTransition(
                opacity: anim,
                child: SlideTransition(
                  position: Tween(
                    begin: const Offset(0, 0.4),
                    end: Offset.zero,
                  ).animate(anim),
                  child: child,
                ),
              ),
              child: Text(
                project?.name ?? 'Promptea',
                key: ValueKey(project?.id),
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 22,
                ),
              ),
            ),
            actions: [
              if (project != null)
                IconButton(
                  tooltip: 'Editar proyecto',
                  icon: const Icon(Icons.tune, color: AppColors.textMuted),
                  onPressed: () async {
                    final store = ref.read(storeProvider);
                    final p =
                        await showProjectDialog(context, project: project);
                    if (p != null) await store?.saveProject(p);
                  },
                ),
            ],
          ),
          // Al cambiar de proyecto, TasksView se crea de nuevo (por su key)
          // y sus tareas vuelven a entrar en cascada.
          body: AnimatedBackdrop(
            child: project == null
                ? (projectsLoading
                    ? const Center(child: CircularProgressIndicator())
                    : _NoProjects(onCreate: _createProject))
                : Container(
                    key: _listKey,
                    child: TasksView(
                      key: ValueKey(project.id),
                      project: project,
                      nextButtonKey: _nextKey,
                    ),
                  ),
          ),
          bottomNavigationBar: project == null
              ? null
              : _BottomActions(
                  addKey: _addKey,
                  generateKey: _generateKey,
                  onAdd: () => Navigator.of(context).push(
                    slideRoute(TaskEditorScreen(project: project)),
                  ),
                  onGenerate: () => Navigator.of(context).push(
                    slideRoute(GeneratorScreen(project: project)),
                  ),
                ),
        ),
        if (_showTutorial)
          Positioned.fill(
            child: TutorialOverlay(steps: steps, onFinish: _finishTutorial),
          ),
      ],
    );
  }
}

class _BottomActions extends StatelessWidget {
  const _BottomActions({
    required this.addKey,
    required this.generateKey,
    required this.onAdd,
    required this.onGenerate,
  });

  final GlobalKey addKey;
  final GlobalKey generateKey;
  final VoidCallback onAdd;
  final VoidCallback onGenerate;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SlideIn(
        offset: const Offset(0, 1),
        child: Container(
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: AppColors.surface.withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: AppColors.border),
            boxShadow: [
              BoxShadow(
                color: AppColors.blue900.withValues(alpha: 0.6),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            children: [
              SizedBox(
                key: addKey,
                height: 52,
                width: 52,
                child: FilledButton(
                  onPressed: onAdd,
                  style: FilledButton.styleFrom(
                    padding: EdgeInsets.zero,
                    backgroundColor: AppColors.surfaceHigh,
                    foregroundColor: AppColors.gold,
                    side: const BorderSide(color: AppColors.goldDeep),
                  ),
                  child: const Icon(Icons.add, size: 28),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SizedBox(
                  key: generateKey,
                  height: 52,
                  child: FilledButton.icon(
                    onPressed: onGenerate,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.blue500,
                      side: BorderSide(
                        color: AppColors.gold.withValues(alpha: 0.8),
                      ),
                    ),
                    icon: const Icon(Icons.auto_awesome),
                    label: const Text('Generar prompt'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NoProjects extends StatelessWidget {
  const _NoProjects({required this.onCreate});
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: SlideIn(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const PrompteaLogo(size: 72),
              const SizedBox(height: 20),
              const Text(
                'Creá tu primer proyecto',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              const Text(
                'Por ejemplo "Pulso". Después le cargás sus tareas.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textMuted),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: onCreate,
                icon: const Icon(Icons.add),
                label: const Text('Nuevo proyecto'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
