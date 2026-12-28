import '../enums/user_role.dart';

/// Centralized permission checks for the IT Daily Task Management app.
class PermissionChecker {
  const PermissionChecker();

  /// Whether the role can create tasks (admin + super_admin)
  static bool canCreateTasks(UserRole role) =>
      role == UserRole.superAdmin || role == UserRole.admin;

  /// Whether the role can manage users (admin + super_admin)
  static bool canManageUsers(UserRole role) =>
      role == UserRole.superAdmin || role == UserRole.admin;

  /// Whether the role can approve/reject reports (admin + super_admin)
  static bool canApproveReports(UserRole role) =>
      role == UserRole.superAdmin || role == UserRole.admin;

  /// Whether the role can change user roles (super_admin only)
  static bool canChangeRoles(UserRole role) => role == UserRole.superAdmin;

  /// Whether the role can access System Settings (super_admin only)
  static bool canAccessSettings(UserRole role) => role == UserRole.superAdmin;

  /// Whether the role can view the Analysis tab (admin + super_admin)
  static bool canViewAnalysis(UserRole role) =>
      role == UserRole.superAdmin || role == UserRole.admin;

  /// Whether the role can view the Users tab (admin + super_admin)
  static bool canViewUsers(UserRole role) =>
      role == UserRole.superAdmin || role == UserRole.admin;

  /// Whether the role can view all tasks (admin + super_admin)
  static bool canViewAllTasks(UserRole role) =>
      role == UserRole.superAdmin || role == UserRole.admin;

  /// Whether the role can delete any task/user (admin + super_admin)
  static bool canDeleteAny(UserRole role) =>
      role == UserRole.superAdmin || role == UserRole.admin;

  /// Whether the role can manage SLA thresholds (admin + super_admin)
  static bool canManageSLA(UserRole role) =>
      role == UserRole.superAdmin || role == UserRole.admin;

  /// Whether the role can view audit logs (admin + super_admin)
  static bool canViewAuditLogs(UserRole role) =>
      role == UserRole.superAdmin || role == UserRole.admin;

  /// Whether a user can update a specific task field.
  /// Regular users can only update status, progressPercent, blockedReason
  /// on tasks assigned to them.
  static bool canUpdateTask({
    required UserRole role,
    required bool isAssignedToCurrentUser,
    required Set<String> changedFields,
  }) {
    if (role == UserRole.superAdmin || role == UserRole.admin) {
      return true;
    }
    if (role == UserRole.user && isAssignedToCurrentUser) {
      const allowed = {'status', 'progressPercent', 'blockedReason', 'updatedAt'};
      return changedFields.every(allowed.contains);
    }
    return false;
  }

  /// Whether a user can read a specific task.
  static bool canReadTask({
    required UserRole role,
    required String assignedToUid,
    required String currentUserUid,
  }) {
    if (role == UserRole.superAdmin || role == UserRole.admin) {
      return true;
    }
    return assignedToUid == currentUserUid;
  }

  /// Whether a user can read a specific report.
  static bool canReadReport({
    required UserRole role,
    required String userId,
    required String currentUserUid,
  }) {
    if (role == UserRole.superAdmin || role == UserRole.admin) {
      return true;
    }
    return userId == currentUserUid;
  }
}