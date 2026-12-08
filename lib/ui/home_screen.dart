import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/errors.dart';
import '../data/migration.dart';
import '../state/providers.dart';
import '../theme/app_theme.dart';
import 'dialogs.dart';
import 'generator_screen.dart';
import 'new_task_sheet.dart';
import 'project_drawer.dart';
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
  // Una key por proyecto: al cambiar de proyecto la lista arranca de nuevo.
  final Map<String, GlobalKey<TasksViewState>> _tasksKeys = {};
  final _addKey = GlobalKey();
  final _generateKey = GlobalKey();
  bool _showTutorial = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeStartTutorial());
  }

  Future<void> _maybeStartTutorial() async {
    // Primera vez con Google: subir lo que había en modo local.
    final user = ref.read(userProvider).value;
    final store = ref.read(storeProvider);
    if (user != null && !user.isLocal && store != null) {
      try {
        final count = await migrateLocalToCloud(store, user.uid);
        if (count > 0 && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(count == 1
                ? 'Subimos tu proyecto a tu cuenta.'
                : 'Subimos tus $count proyectos a tu cuenta.'),
          ));
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            duration: const Duration(seconds: 8),
            content: Text(
              'No se pudieron subir tus proyectos del celular a tu cuenta '
              '(${friendlyError(e)}). Se vuelve a intentar la próxima vez '
              'que abras la app.',
            ),
          ));
        }
      }
    }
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
            'Movelas con los puntos ⋮⋮ de la derecha. Deslizá a la derecha para '
            'completar y a la izquierda para borrar.',
      ),
      TutorialStep(
        target: _addKey,
        title: 'Creá una tarea',
        text: 'Con este botón creás una tarea en pocos pasos. Escribí y tocá '
            '✓ (o Enter) para crearla. Si salís sin terminar, queda como '
            'borrador.',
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
          // La pantalla principal no tiene campos de texto: al abrirse el
          // teclado (en el modal de nueva tarea) el fondo no se mueve.
          resizeToAvoidBottomInset: false,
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
                  key: _nextKey,
                  tooltip: '¿Qué sigo?',
                  icon: const Icon(Icons.bolt_rounded, color: AppColors.gold),
                  onPressed: () =>
                      _tasksKeys[project.id]?.currentState?.goToNext(),
                ),
              const SizedBox(width: 4),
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
                    // Al cambiar de proyecto, la lista vieja se va y la
                    // nueva entra deslizándose.
                    child: AnimatedSwitcher(
                      duration: AppDurations.normal,
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      transitionBuilder: (child, anim) => FadeTransition(
                        opacity: anim,
                        child: SlideTransition(
                          position: Tween(
                            begin: const Offset(-0.12, 0),
                            end: Offset.zero,
                          ).animate(anim),
                          child: child,
                        ),
                      ),
                      child: TasksView(
                        key: _tasksKeys.putIfAbsent(
                          project.id,
                          GlobalKey<TasksViewState>.new,
                        ),
                        project: project,
                      ),
                    ),
                  ),
          ),
          // Botón "Nueva tarea": dorado, suelto, arriba a la derecha de la barra.
          floatingActionButton: project == null
              ? null
              : SlideIn(
                  index: 2,
                  offset: const Offset(0, 1.2),
                  child: Pressable(
                    child: FloatingActionButton(
                    key: _addKey,
                    tooltip: 'Nueva tarea',
                    onPressed: () =>
                        showNewTaskSheet(context, ref, project: project),
                    backgroundColor: AppColors.gold,
                    foregroundColor: AppColors.background,
                    shape: const CircleBorder(),
                    child: const Icon(Icons.add_rounded, size: 32),
                  ),
                  ),
                ),
          floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
          bottomNavigationBar: project == null
              ? null
              : _BottomActions(
                  generateKey: _generateKey,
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
  const _BottomActions({required this.generateKey, required this.onGenerate});

  final GlobalKey generateKey;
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
              Expanded(
                child: Pressable(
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
