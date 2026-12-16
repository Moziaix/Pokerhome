import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/supabase.dart';
import '../domain/stats.dart';

final sessionResultsProvider =
    FutureProvider.family<List<SessionResult>, String>((ref, groupId) async {
      final rows = await ref
          .watch(supabaseProvider)
          .from('session_results')
          .select()
          .eq('group_id', groupId);
      return rows.map(SessionResult.fromJson).toList();
    });
