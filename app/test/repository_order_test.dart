import 'dart:convert';

import 'package:cookbook/data/models.dart';
import 'package:cookbook/data/repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _me = '00000000-0000-0000-0000-000000000001';
const _recipe = '00000000-0000-0000-0000-0000000000aa';

/// Rows as the database might hand them back before sorting.
final _tables = <String, List<Map<String, dynamic>>>{
  'recipe_ingredients': [
    {'position': 2, 'line': 'sale'},
    {'position': 0, 'line': 'farina'},
    {'position': 1, 'line': 'uova'},
  ],
  'recipe_steps': [
    {'position': 1, 'body': 'Mescola.'},
    {'position': 2, 'body': 'Inforna.'},
    {'position': 0, 'body': 'Accendi il forno.'},
  ],
  'comments': [
    {'id': 'c2', 'author_id': _me, 'body': 'Second', 'created_at': '2026-12-02T10:00:00Z'},
    {'id': 'c3', 'author_id': _me, 'body': 'Third', 'created_at': '2026-12-03T10:00:00Z'},
    {'id': 'c1', 'author_id': _me, 'body': 'First', 'created_at': '2026-12-01T10:00:00Z'},
  ],
  'recipe_cards': [],
  'favorites': [],
};

const _card = {
  'id': _recipe,
  'author_id': _me,
  'author_username': 'me',
  'author_display_name': 'Me',
  'title': 'Torta',
};

http.Response _json(Object body, http.Request req) =>
    http.Response(jsonEncode(body), 200, request: req, headers: {'content-type': 'application/json'});

/// Answers like PostgREST: sorts rows by the `order` parameter (column.asc or
/// column.desc), so the test sees what the app would see. What the app sent
/// to rpc/following_recipes is added to [rpcBodies].
http.Client _postgrest([List<Map<String, dynamic>>? rpcBodies]) => MockClient((req) async {
      if (req.url.path.endsWith('/rpc/following_recipes')) {
        rpcBodies?.add(jsonDecode(req.body) as Map<String, dynamic>);
        return _json(<Object>[], req);
      }
      final table = req.url.pathSegments.last;
      if (req.headers['Accept'] == 'application/vnd.pgrst.object+json') {
        return _json(_card, req);
      }
      final rows = [..._tables[table]!];
      final order = req.url.queryParameters['order'];
      if (order != null) {
        final [column, direction, ...] = order.split('.');
        rows.sort((a, b) => Comparable.compare(a[column] as Comparable, b[column] as Comparable));
        if (direction == 'desc') rows.setAll(0, rows.reversed.toList());
      }
      return _json(rows, req);
    });

Future<Repository> _repository([List<Map<String, dynamic>>? rpcBodies]) async {
  final client = SupabaseClient('http://localhost', 'anon', httpClient: _postgrest(rpcBodies));
  await client.auth.setInitialSession(jsonEncode({
    'access_token': 'token',
    'token_type': 'bearer',
    'user': {
      'id': _me,
      'aud': 'authenticated',
      'app_metadata': {},
      'user_metadata': {},
      'created_at': '2026-12-01T00:00:00Z',
    },
  }));
  return Repository(client);
}

void main() {
  test('a recipe comes back with its ingredients and steps first to last', () async {
    final r = await (await _repository()).recipe(_recipe);
    expect(r.ingredients.map((i) => i.line), ['farina', 'uova', 'sale']);
    expect(r.steps.map((s) => s.body), ['Accendi il forno.', 'Mescola.', 'Inforna.']);
  });

  test('comments come back oldest first', () async {
    final c = await (await _repository()).comments(_recipe);
    expect(c.map((c) => c.body), ['First', 'Second', 'Third']);
  });

  test('following_recipes gets the sort, and without one the old body', () async {
    final rpcBodies = <Map<String, dynamic>>[];
    final repo = await _repository(rpcBodies);
    await repo.followingRecipes(sort: RecipeSort.forYou);
    await repo.followingRecipes();
    expect(rpcBodies[0], {'kind': null, 'page_size': 20, 'page': 0, 'sort': 'for_you'});
    expect(rpcBodies[1], {'kind': null, 'page_size': 20, 'page': 0});
  });
}
