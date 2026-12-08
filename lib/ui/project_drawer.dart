import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/project.dart';
import '../state/providers.dart';
import '../theme/app_theme.dart';
import 'dialogs.dart';
import 'widgets.dart';

/// Menú lateral para navegar entre proyectos.
/// Se abre con el botón ☰ o deslizando desde el borde izquierdo.
class ProjectDrawer extends ConsumerWidget {
  const ProjectDrawer({super.key, required this.onShowTutorial});

  final VoidCallback onShowTutorial;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(userProvider).value;
    final projects = ref.watch(projectsProvider).value ?? const <Project>[];
    final current = ref.watch(currentProjectProvider);
    final store = ref.watch(storeProvider);

    Future<void> createProject() async {
      final p = await showProjectDialog(context, nextOrder: projects.length);
      if (p == null || store == null) return;
      await store.saveProject(p);
      ref.read(selectedProjectIdProvider.notifier).select(p.id);
      if (context.mounted) Navigator.of(context).pop();
    }

    return Drawer(
      width: 310,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Encabezado con el usuario.
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
              child: Row(
                children: [
                  const PrompteaLogo(size: 44),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Promptea',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          user == null
                              ? ''
                              : (user.isLocal
                                  ? 'Modo local'
                                  : (ref.watch(usernameProvider).value ??
                                      user.email)),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 12, 20, 8),
              child: SectionLabel('Proyectos'),
            ),
            Expanded(
              child: projects.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(20),
                      child: Text(
                        'Todavía no tenés proyectos.',
                        style: TextStyle(color: AppColors.textMuted),
                      ),
                    )
                  : ReorderableListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      buildDefaultDragHandles: false,
                      itemCount: projects.length,
                      onReorderItem: (oldIndex, newIndex) {
                        if (store == null) return;
                        final ids = projects.map((p) => p.id).toList();
                        ids.insert(newIndex, ids.removeAt(oldIndex));
                        store.reorderProjects(ids);
                      },
                      itemBuilder: (context, i) {
                        final p = projects[i];
                        return SlideIn(
                          key: ValueKey(p.id),
                          index: i,
                          offset: const Offset(-0.3, 0),
                          child: _ProjectTile(
                            project: p,
                            index: i,
                            selected: p.id == current?.id,
                          ),
                        );
                      },
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: OutlinedButton.icon(
                onPressed: createProject,
                icon: const Icon(Icons.add),
                label: const Text('Nuevo proyecto'),
              ),
            ),
            const Divider(height: 24),
            // Para probar cómo entran las tareas y quedarse con la que guste.
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Animación de la lista',
                      style: TextStyle(color: AppColors.textMuted, fontSize: 13),
                    ),
                  ),
                  SegmentedButton<EntryStyle>(
                    showSelectedIcon: false,
                    style: SegmentedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      selectedBackgroundColor: AppColors.blue700,
                      selectedForegroundColor: Colors.white,
                    ),
                    segments: const [
                      ButtonSegment(value: EntryStyle.pop, label: Text('Pop')),
                      ButtonSegment(
                        value: EntryStyle.slideLeft,
                        label: Text('Deslizar'),
                      ),
                    ],
                    selected: {
                      ref.watch(listAnimationProvider) == EntryStyle.pop
                          ? EntryStyle.pop
                          : EntryStyle.slideLeft,
                    },
                    onSelectionChanged: (s) =>
                        ref.read(listAnimationProvider.notifier).set(s.first),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            ListTile(
              leading: const Icon(Icons.school_outlined, color: AppColors.gold),
              title: const Text('Ver tutorial'),
              onTap: () {
                Navigator.of(context).pop();
                onShowTutorial();
              },
            ),
            if (user != null && !user.isLocal)
              ListTile(
                leading: const Icon(Icons.logout, color: AppColors.textMuted),
                title: const Text('Cerrar sesión'),
                onTap: () async {
                  Navigator.of(context).pop();
                  await ref.read(authServiceProvider).signOut();
                },
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

class _ProjectTile extends ConsumerWidget {
  const _ProjectTile({
    required this.project,
    required this.index,
    required this.selected,
  });

  final Project project;
  final int index;
  final bool selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tasks = ref.watch(tasksProvider(project.id)).value ?? const [];
    final punctual = tasks.where((t) => t.isPunctual && !t.draft).toList();
    final done = punctual.where((t) => t.done).length;
    final store = ref.watch(storeProvider);

    Future<void> onMenu(String action) async {
      if (store == null) return;
      if (action == 'edit') {
        final p = await showProjectDialog(context, project: project);
        if (p != null) await store.saveProject(p);
      } else if (action == 'delete') {
        final ok = await confirmDialog(
          context,
          title: 'Borrar "${project.name}"',
          message: tasks.isEmpty
              ? 'El proyecto está vacío.'
              : 'También se borran sus ${tasks.length} tareas. '
                  'No se puede deshacer.',
        );
        if (ok) {
          await store.deleteProject(project.id);
          if (selected) {
            ref.read(selectedProjectIdProvider.notifier).select(null);
          }
        }
      }
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: AnimatedContainer(
        duration: AppDurations.normal,
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          gradient: selected
              ? LinearGradient(colors: [
                  AppColors.blue700.withValues(alpha: 0.55),
                  AppColors.blue900.withValues(alpha: 0.25),
                ])
              : null,
          border: Border.all(
            color: selected
                ? AppColors.gold.withValues(alpha: 0.7)
                : Colors.transparent,
          ),
        ),
        child: ListTile(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          contentPadding: const EdgeInsets.only(left: 6, right: 0),
          leading: ReorderableDragStartListener(
            index: index,
            child: const Padding(
              padding: EdgeInsets.all(8),
              child: Icon(Icons.drag_indicator, color: AppColors.textMuted),
            ),
          ),
          title: Text(
            project.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
          subtitle: Text(
            punctual.isEmpty ? 'Sin tareas' : '$done/${punctual.length} hechas',
            style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
          ),
          trailing: PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert, color: AppColors.textMuted),
            onSelected: onMenu,
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'edit', child: Text('Editar')),
              PopupMenuItem(value: 'delete', child: Text('Borrar')),
            ],
          ),
          onTap: () {
            ref.read(selectedProjectIdProvider.notifier).select(project.id);
            Navigator.of(context).pop();
          },
        ),
      ),
    );
  }
}
