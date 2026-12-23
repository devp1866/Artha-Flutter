import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/repositories/repository_interfaces.dart';
import '../../../core/supabase/supabase_paging.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../models/import_job.dart';

class ImportJobRepository implements IImportJobRepository {
  final SupabaseClient _client;
  ImportJobRepository(this._client);

  @override
  Future<List<ImportJob>> fetchAll(String userId) async {
    return fetchAllPaged<ImportJob>(
      idOf: (j) => j.id,
      fetchPage: (from, to) async {
        final rows = await _client
            .from('import_jobs')
            .select()
            .eq('user_id', userId)
            .order('created_at', ascending: false)
            .order('id', ascending: false)
            .range(from, to);
        return (rows as List)
            .map((r) => ImportJob.fromMap(Map<String, dynamic>.from(r as Map)))
            .toList();
      },
    );
  }

  @override
  Future<ImportJob> insert(ImportJob job) async {
    final row = await _client
        .from('import_jobs')
        .insert(job.toInsertMap())
        .select()
        .single();
    return ImportJob.fromMap(row);
  }
  
  /// Deleting the job will also cascade-delete all expenses linked to it via Supabase ON DELETE CASCADE
  @override
  Future<void> delete(String id) async {
    await _client.from('import_jobs').delete().eq('id', id);
  }
}

final importJobRepositoryProvider = Provider<IImportJobRepository>((ref) {
  return ImportJobRepository(ref.watch(supabaseClientProvider));
});

final importJobsProvider = FutureProvider.autoDispose<List<ImportJob>>((ref) async {
  final repo = ref.watch(importJobRepositoryProvider);
  final client = ref.watch(supabaseClientProvider);
  final userId = client.auth.currentUser?.id;
  if (userId == null) return [];

  return repo.fetchAll(userId);
});
