import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:purevideo/core/services/merg_service.dart';
import 'package:purevideo/core/services/settings_service.dart';
import 'package:purevideo/core/utils/supported_enum.dart';
import 'package:purevideo/data/models/movie_model.dart';
import 'package:purevideo/data/repositories/auth_repository.dart';
import 'package:purevideo/data/repositories/search_repository.dart';
import 'package:purevideo/presentation/search/bloc/search_event.dart';
import 'package:purevideo/presentation/search/bloc/search_state.dart';
import 'package:purevideo/di/injection_container.dart';

EventTransformer<T> _restartable<T>() {
  return (Stream<T> events, EventMapper<T> mapper) {
    return Stream<T>.multi((controller) {
      StreamSubscription<T>? innerSub;
      final outerSub = events.listen(
        (T event) {
          innerSub?.cancel();
          innerSub = mapper(event).listen(
            controller.add,
            onError: controller.addError,
          );
        },
        onError: controller.addError,
        onDone: () async {
          await innerSub?.cancel();
          controller.close();
        },
      );
      controller.onCancel = () async {
        await innerSub?.cancel();
        await outerSub.cancel();
      };
    });
  };
}

class SearchBloc extends Bloc<SearchEvent, SearchState> {
  final Map<SupportedService, AuthRepository> _authRepositories = getIt();
  final Map<SupportedService, SearchRepository> _searchRepositories = getIt();
  final SettingsService _settingsService = getIt<SettingsService>();
  int _searchSeq = 0;

  SearchBloc() : super(const SearchInitial()) {
    on<SearchRequested>(_onSearchRequested, transformer: _restartable());
    on<SearchCleared>(_onSearchCleared);
  }

  Future<void> _onSearchRequested(
    SearchRequested event,
    Emitter<SearchState> emit,
  ) async {
    final seq = ++_searchSeq;
    final q = event.query.trim();
    if (q.isEmpty) {
      emit(const SearchInitial());
      return;
    }

    emit(const SearchLoading());

    try {
      final loggedServiceEntries = _searchRepositories.entries
          .where((entry) =>
              _authRepositories[entry.key]?.getAccount() != null &&
              _settingsService.isServiceEnabled(entry.key))
          .toList();

      if (loggedServiceEntries.isEmpty) {
        emit(const SearchError('Zaloguj się w Ustawieniach aby wyszukiwać filmy'));
        return;
      }

      final merge = getIt<MergeService>();
      final results = <MovieModel>[];

      final searchFutures = loggedServiceEntries.map((entry) async {
        try {
          return await entry.value
              .searchMovies(q)
              .timeout(const Duration(seconds: 18));
        } catch (e) {
          debugPrint('Search error on ${entry.key}: $e');
          return <ServiceMovieModel>[];
        }
      }).toList();

      final searchLists = await Future.wait(searchFutures, eagerError: false);
      if (seq != _searchSeq || emit.isDone) return;

      for (final list in searchLists) {
        final clean = list
            .where((s) =>
                !_settingsService.isUrlLinkless(s.url) &&
                s.url.trim().isNotEmpty &&
                s.title.trim().isNotEmpty)
            .toList();
        await merge.addFromServiceTemp(clean, results);
      }

      if (seq != _searchSeq || emit.isDone) return;
      emit(SearchLoaded(results));
    } catch (e) {
      if (seq != _searchSeq || emit.isDone) return;
      emit(SearchError(e.toString()));
    }
  }

  Future<void> _onSearchCleared(
    SearchCleared event,
    Emitter<SearchState> emit,
  ) async {
    ++_searchSeq;
    emit(const SearchInitial());
  }
}
