import 'package:purevideo/data/models/movie_model.dart';
import 'package:purevideo/data/repositories/bajeczki/bajeczki_movie_repository.dart';
import 'package:purevideo/data/repositories/search_repository.dart';

class BajeczkiSearchRepository implements SearchRepository {
  @override
  Future<List<ServiceMovieModel>> searchMovies(String query) async {
    final q = query.trim();
    if (q.isEmpty) return const [];
    return BajeczkiMovieRepository.queryCatalog(
      query: q,
      moviesLimit: 25,
      showsLimit: 25,
    );
  }
}
