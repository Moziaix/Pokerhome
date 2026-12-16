class Group {
  const Group({
    required this.id,
    required this.name,
    required this.currency,
    required this.inviteCode,
  });

  final String id;
  final String name;
  final String currency;
  final String inviteCode;

  factory Group.fromJson(Map<String, dynamic> j) => Group(
    id: j['id'] as String,
    name: j['name'] as String,
    currency: j['currency'] as String? ?? 'EUR',
    inviteCode: j['invite_code'] as String,
  );
}

class Member {
  const Member({
    required this.id,
    required this.groupId,
    required this.displayName,
    required this.role,
    this.userId,
  });

  final String id;
  final String groupId;
  final String? userId;
  final String displayName;
  final String role;

  bool get isGuest => userId == null;
  bool get isAdmin => role == 'owner' || role == 'admin';

  factory Member.fromJson(Map<String, dynamic> j) => Member(
    id: j['id'] as String,
    groupId: j['group_id'] as String,
    userId: j['user_id'] as String?,
    displayName: j['display_name'] as String,
    role: j['role'] as String? ?? 'member',
  );
}
