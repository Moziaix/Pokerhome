import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase.dart';
import '../domain/models.dart';

final groupsRepositoryProvider = Provider<GroupsRepository>(
  (ref) => GroupsRepository(ref.watch(supabaseProvider)),
);

final myGroupsProvider = FutureProvider<List<Group>>(
  (ref) => ref.watch(groupsRepositoryProvider).myGroups(),
);

final groupProvider = FutureProvider.family<Group, String>(
  (ref, id) => ref.watch(groupsRepositoryProvider).group(id),
);

final membersProvider = FutureProvider.family<List<Member>, String>(
  (ref, groupId) => ref.watch(groupsRepositoryProvider).members(groupId),
);

class GroupsRepository {
  GroupsRepository(this._db);
  final SupabaseClient _db;

  Future<List<Group>> myGroups() async {
    final rows = await _db.from('groups').select().order('created_at');
    return rows.map(Group.fromJson).toList();
  }

  Future<Group> group(String id) async =>
      Group.fromJson(await _db.from('groups').select().eq('id', id).single());

  Future<Group> create(String name) async {
    final row = await _db.rpc('create_group', params: {'p_name': name});
    return Group.fromJson(row as Map<String, dynamic>);
  }

  Future<Group> join(String code) async {
    final row = await _db.rpc('join_group_by_code', params: {'p_code': code});
    return Group.fromJson(row as Map<String, dynamic>);
  }

  Future<List<Member>> members(String groupId) async {
    final rows = await _db
        .from('group_members')
        .select()
        .eq('group_id', groupId)
        .order('display_name');
    return rows.map(Member.fromJson).toList();
  }

  Future<Member> addGuest(String groupId, String name) async {
    final row = await _db
        .from('group_members')
        .insert({'group_id': groupId, 'display_name': name.trim()})
        .select()
        .single();
    return Member.fromJson(row);
  }

  Future<void> renameMember(String memberId, String name) => _db
      .from('group_members')
      .update({'display_name': name.trim()})
      .eq('id', memberId);

  Future<void> claimGuest(String memberId) =>
      _db.rpc('claim_guest_member', params: {'p_member_id': memberId});

  Future<void> leave(String groupId, String userId) => _db
      .from('group_members')
      .delete()
      .eq('group_id', groupId)
      .eq('user_id', userId);
}
