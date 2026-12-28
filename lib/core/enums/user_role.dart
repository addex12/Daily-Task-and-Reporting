import 'package:material_ui/material_ui.dart';
enum UserRole {
  user('user'),
  admin('admin'),
  superAdmin('super_admin');

  Color get color {
    switch (this) {
      case UserRole.superAdmin:
        return const Color(0xFF6A1B9A);
      case UserRole.admin:
        return const Color(0xFF1565C0);
      case UserRole.user:
        return const Color(0xFF2E7D32);
    }
  }


  const UserRole(this.code);
  final String code;

  static UserRole fromCode(String? raw) {
    final c = (raw ?? 'user').trim().toLowerCase().replaceAll('-', '_');
    for (final r in UserRole.values) {
      if (r.code == c) return r;
    }
    return UserRole.user;
  }

  String get displayTitle {
    switch (this) {
      case UserRole.superAdmin:
        return 'IT Manager';
      case UserRole.admin:
        return 'System Administrator';
      case UserRole.user:
        return 'IT Support Intern';
    }
  }

  String get shortTitle {
    switch (this) {
      case UserRole.superAdmin:
        return 'IT Manager';
      case UserRole.admin:
        return 'System Admin';
      case UserRole.user:
        return 'IT Support';
    }
  }

  bool get canCreateTasks => true;
  bool get canDeleteAny => this == UserRole.admin || this == UserRole.superAdmin;
  bool get canViewAllTasks => this == UserRole.admin || this == UserRole.superAdmin;
  bool get canManageUsers => this == UserRole.admin || this == UserRole.superAdmin;
  bool get canApproveReports => this == UserRole.admin || this == UserRole.superAdmin;
  bool get canChangeRoles => this == UserRole.superAdmin;
  bool get canAccessSettings => this == UserRole.superAdmin;
  bool get canViewAnalysis => this == UserRole.admin || this == UserRole.superAdmin;
  bool get canViewUsers => this == UserRole.admin || this == UserRole.superAdmin;
  bool get canSeeAnalysis => canViewAnalysis;
  bool get canSeeUsers => canViewUsers;
  bool get isAdmin => this == UserRole.admin || this == UserRole.superAdmin;
  bool get isSuperAdmin => this == UserRole.superAdmin;
  bool get isUser => this == UserRole.user;
}
