import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bloompath/models/roadmap.dart';
import 'package:bloompath/models/task.dart';
import 'package:bloompath/providers/auth_provider.dart';
import 'package:bloompath/providers/theme_provider.dart';
import 'package:bloompath/services/firestore_service.dart';

/// Exposes the active [PathwayPersistenceService] ([MockFirestoreService] when
/// `USE_MOCK_AI=true` or Firebase is not initialized, [FirestoreService]
/// otherwise).
final firestoreServiceProvider = Provider<PathwayPersistenceService>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  if (shouldUseMockPersistence()) {
    final service = MockFirestoreService(prefs: prefs);
    ref.onDispose(service.dispose);
    return service;
  }
  return FirestoreService();
});

/// Reactive pathway state for the currently authenticated user.
@immutable
class RoadmapState {
  const RoadmapState({
    this.pathways = const <PersistedPathway>[],
    this.isLoading = false,
    this.isMutating = false,
    this.errorMessage,
    this.isMutationError = false,
  });

  final List<PersistedPathway> pathways;
  final bool isLoading;
  final bool isMutating;
  final String? errorMessage;
  final bool isMutationError;

  // The originating button or sheet already reports a failed write.
  String? get loadError => isMutationError ? null : errorMessage;

  List<PersistedPathway> get activePathways =>
      List<PersistedPathway>.unmodifiable(
        pathways.where((pathway) => pathway.status == PathwayStatus.active),
      );

  List<PersistedPathway> get pausedPathways =>
      List<PersistedPathway>.unmodifiable(
        pathways.where((pathway) => pathway.status == PathwayStatus.paused),
      );

  List<PersistedPathway> get archivedPathways =>
      List<PersistedPathway>.unmodifiable(
        pathways.where((pathway) => pathway.status == PathwayStatus.archived),
      );

  List<PersistedPathway> get completedPathways =>
      List<PersistedPathway>.unmodifiable(
        pathways.where((pathway) => pathway.status == PathwayStatus.completed),
      );

  List<Task> get activeTasks => List<Task>.unmodifiable(
    activePathways.expand((pathway) => pathway.allTasks),
  );

  PersistedPathway? pathwayById(String id) =>
      pathways.where((pathway) => pathway.id == id).firstOrNull;

  Task? taskAt(String pathwayId, int phaseIndex, int taskIndex) =>
      pathwayById(pathwayId)?.roadmap.phases
          .elementAtOrNull(phaseIndex)
          ?.tasks
          .elementAtOrNull(taskIndex);

  /// Returns all persisted tasks belonging to [pathwayId] in order.
  List<Task> tasksForPathway(String pathwayId) =>
      pathwayById(pathwayId)?.allTasks ?? const <Task>[];

  RoadmapState copyWith({
    List<PersistedPathway>? pathways,
    bool? isLoading,
    bool? isMutating,
    String? errorMessage,
    bool isMutationError = false,
    bool clearError = false,
  }) {
    return RoadmapState(
      pathways: pathways ?? this.pathways,
      isLoading: isLoading ?? this.isLoading,
      isMutating: isMutating ?? this.isMutating,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      isMutationError:
          !clearError &&
          (errorMessage == null ? this.isMutationError : isMutationError),
    );
  }
}

/// Manages persisted user pathways and tasks integrated with [authStateProvider].
class RoadmapNotifier extends Notifier<RoadmapState> {
  StreamSubscription<List<PersistedPathway>>? _subscription;
  int _generation = 0;

  @override
  RoadmapState build() {
    final generation = ++_generation;

    _subscription?.cancel();
    _subscription = null;

    ref.onDispose(() {
      _generation++;
      _subscription?.cancel();
      _subscription = null;
    });

    final authAsync = ref.watch(authStateProvider);
    final service = ref.watch(firestoreServiceProvider);

    if (authAsync.isLoading) {
      return const RoadmapState(isLoading: true);
    }

    final user = authAsync.valueOrNull;
    if (user == null || user.id.trim().isEmpty) {
      return const RoadmapState(
        pathways: <PersistedPathway>[],
        isLoading: false,
      );
    }

    final uid = user.id.trim();
    _subscription = service
        .watchPathways(uid)
        .listen(
          (items) {
            if (generation != _generation) return;
            state = state.copyWith(
              pathways: List<PersistedPathway>.unmodifiable(items),
              isLoading: false,
              clearError: true,
            );
          },
          onError: (Object error, StackTrace _) {
            if (generation != _generation) return;
            state = state.copyWith(
              isLoading: false,
              errorMessage: 'Could not load your saved pathways.',
            );
          },
        );

    return const RoadmapState(isLoading: true);
  }

  /// Starts [roadmap] for the signed-in user and persists it atomically.
  Future<PersistedPathway> startPathway(
    Roadmap roadmap, {
    String source = 'template',
  }) => _mutate(
    'Could not start pathway.',
    (service, uid) => service.saveRoadmap(uid, roadmap, source: source),
    (saved) => [saved, ...state.pathways.where((item) => item.id != saved.id)],
  );

  Future<void> pausePathway(String pathwayId) => _updateStatus(
    pathwayId,
    PathwayStatus.paused,
    'Could not pause pathway.',
    (service, uid) => service.pausePathway(uid, pathwayId),
  );

  Future<void> resumePathway(String pathwayId) => _updateStatus(
    pathwayId,
    PathwayStatus.active,
    'Could not resume pathway.',
    (service, uid) => service.resumePathway(uid, pathwayId),
  );

  Future<void> archivePathway(String pathwayId) => _updateStatus(
    pathwayId,
    PathwayStatus.archived,
    'Could not archive pathway.',
    (service, uid) => service.archivePathway(uid, pathwayId),
  );

  Future<void> _updateStatus(
    String pathwayId,
    PathwayStatus status,
    String fallback,
    Future<void> Function(PathwayPersistenceService, String) write,
  ) => _mutate<void>(
    fallback,
    write,
    (_) => [
      for (final item in state.pathways)
        if (item.id == pathwayId && item.status != status)
          item.copyWith(status: status, updatedAt: DateTime.now().toUtc())
        else
          item,
    ],
  );

  Future<void> setTaskStatus(
    String pathwayId,
    int phaseIndex,
    int taskIndex, {
    required bool completed,
    required bool skipped,
  }) async {
    await _editTask(
      pathwayId,
      phaseIndex,
      taskIndex,
      TaskEdit.status(completed: completed, skipped: skipped),
    );
  }

  Future<void> setReminderTime(
    String pathwayId,
    int phaseIndex,
    int taskIndex,
    String time,
  ) async {
    await _editTask(pathwayId, phaseIndex, taskIndex, TaskEdit.reminder(time));
  }

  Future<void> _editTask(
    String pathwayId,
    int phaseIndex,
    int taskIndex,
    TaskEdit edit,
  ) async {
    await _mutate<Task>(
      'Could not update task.',
      (service, uid) =>
          service.editor.editTask(uid, pathwayId, phaseIndex, taskIndex, edit),
      (updated) => state.pathways.map((item) {
        if (item.id != pathwayId) return item;
        final phases = item.roadmap.phases.toList();
        final phase = phases[phaseIndex];
        if (phase.tasks[taskIndex] == updated) return item;
        final tasks = phase.tasks.toList()..[taskIndex] = updated;
        phases[phaseIndex] = phase.copyWith(tasks: tasks);
        return item.copyWith(
          roadmap: item.roadmap.copyWith(phases: phases),
          updatedAt: DateTime.now().toUtc(),
        );
      }).toList(),
    );
  }

  /// Deletes [pathwayId] and its tasks subcollection.
  Future<void> deletePathway(String pathwayId) => _mutate<void>(
    'Could not delete pathway.',
    (service, uid) => service.deletePathway(uid, pathwayId),
    (_) => state.pathways.where((item) => item.id != pathwayId).toList(),
  );

  // Merge only after persistence succeeds and only into the original session.
  Future<T> _mutate<T>(
    String fallback,
    Future<T> Function(PathwayPersistenceService, String) write,
    List<PersistedPathway> Function(T) merge,
  ) async {
    final uid = _requireSignedInUid();
    if (state.isMutating) throw StateError('A pathway update is in progress.');
    final generation = _generation;
    state = state.copyWith(isMutating: true, clearError: true);
    try {
      final result = await write(ref.read(firestoreServiceProvider), uid);
      if (generation == _generation) {
        state = state.copyWith(
          pathways: List<PersistedPathway>.unmodifiable(merge(result)),
          isLoading: false,
          isMutating: false,
          clearError: true,
        );
      }
      return result;
    } catch (error) {
      if (generation == _generation) {
        state = state.copyWith(
          isMutating: false,
          errorMessage: _friendlyError(error, fallback: fallback),
          isMutationError: true,
        );
      }
      rethrow;
    }
  }

  /// Re-fetches all persisted pathways for the active user.
  Future<void> refresh() async {
    final uid = ref.read(authStateProvider).valueOrNull?.id.trim();
    if (uid == null || uid.isEmpty) return;

    final generation = _generation;
    final previous = state.pathways;
    final service = ref.read(firestoreServiceProvider);
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final items = await service.fetchPathways(uid);
      if (generation != _generation || previous != state.pathways) return;
      state = state.copyWith(
        pathways: List<PersistedPathway>.unmodifiable(items),
        isLoading: false,
        clearError: true,
      );
    } catch (error) {
      if (generation != _generation || previous != state.pathways) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: _friendlyError(
          error,
          fallback: 'Could not refresh pathways.',
        ),
      );
    }
  }

  String _requireSignedInUid() {
    final uid = ref.read(authStateProvider).valueOrNull?.id.trim();
    if (uid == null || uid.isEmpty) {
      throw StateError('Please sign in before managing pathways.');
    }
    return uid;
  }

  String _friendlyError(Object error, {required String fallback}) {
    if (error is StateError) return error.message;
    return fallback;
  }
}

final roadmapProvider = NotifierProvider<RoadmapNotifier, RoadmapState>(
  RoadmapNotifier.new,
);
