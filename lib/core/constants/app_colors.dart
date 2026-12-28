import 'package:material_ui/material_ui.dart';

import '../enums/user_role.dart';

/// App color palette matching the existing screenshots:
/// - Light lavender/grey background (#F3F4F8)
/// - White cards with rounded corners (16dp radius)
/// - Blue primary accent (#3D5AFE indigo-blue)
/// - Priority color bars on task cards
class AppColors {
  // ── Primary (indigo-blue) ──
  static const primary = Color(0xFF3D5AFE);
  static const primaryLight = Color(0xFF8187FF);
  static const primaryDark = Color(0xFF0031CA);
  static const primaryContainer = Color(0xFFE8EBFF);

  // ── Background ──
  static const background = Color(0xFFF3F4F8);
  static const surface = Color(0xFFFFFFFF);
  static const surfaceVariant = Color(0xFFEEEFF5);
  static const surfaceDim = Color(0xFFD9DAE4);

  // ── Text ──
  static const textPrimary = Color(0xFF1A1A2E);
  static const textSecondary = Color(0xFF5B5B73);
  static const textHint = Color(0xFF9A9AA8);
  static const textOnPrimary = Color(0xFFFFFFFF);

  // ── Priority colors ──
  static const urgent = Color(0xFFD32F2F);
  static const high = Color(0xFFF57C00);
  static const medium = Color(0xFF1976D2);
  static const low = Color(0xFF757575);

  // ── Status colors ──
  static const statusPending = Color(0xFFF9A825);
  static const statusInProgress = Color(0xFF1565C0);
  static const statusCompleted = Color(0xFF2E7D32);
  static const statusBlocked = Color(0xFFC62828);
  static const statusCancelled = Color(0xFF757575);
  static const statusPendingReview = Color(0xFF7B61FF);

  // ── SLA colors ──
  static const slaSafe = Color(0xFF2E7D32);
  static const slaWarning = Color(0xFFF57C00);
  static const slaBreach = Color(0xFFD32F2F);

  // ── Report status colors ──
  static const reportSubmitted = Color(0xFF757575);
  static const reportApproved = Color(0xFF2E7D32);
  static const reportRejected = Color(0xFFD32F2F);
  static const reportNeedsRevision = Color(0xFFF57C00);

  // ── Semantic ──
  static const success = Color(0xFF2E7D32);
  static const error = Color(0xFFD32F2F);
  static const warning = Color(0xFFF57C00);
  static const info = Color(0xFF1976D2);

  static const divider = Color(0xFFE8E8F0);
  static const chipBackground = Color(0xFFF0F1F5);
  static const shimmerBase = Color(0xFFEBECF0);
  static const shimmerHighlight = Color(0xFFF5F5F8);

  // Role badge colors
  static const roleSuperAdmin = Color(0xFF6A1B9A);   // purple
  static const roleAdmin = Color(0xFF1565C0);         // blue
  static const roleUser = Color(0xFF2E7D32);          // green
}

/// Priority → color lookup
Color priorityColor(String priority) {
  switch (priority.toLowerCase()) {
    case 'urgent':
      return AppColors.urgent;
    case 'high':
      return AppColors.high;
    case 'medium':
      return AppColors.medium;
    case 'low':
    default:
      return AppColors.low;
  }
}

/// Status → color lookup
Color statusColor(String status) {
  switch (status.toLowerCase()) {
    case 'pending':
      return AppColors.statusPending;
    case 'in_progress':
      return AppColors.statusInProgress;
    case 'completed':
      return AppColors.statusCompleted;
    case 'blocked':
      return AppColors.statusBlocked;
    case 'cancelled':
      return AppColors.statusCancelled;
    case 'pending_review':
      return AppColors.statusPendingReview;
    default:
      return AppColors.textSecondary;
  }
}

/// Report status → color lookup
Color reportStatusColor(String status) {
  switch (status.toLowerCase()) {
    case 'submitted':
      return AppColors.reportSubmitted;
    case 'approved':
      return AppColors.reportApproved;
    case 'rejected':
      return AppColors.reportRejected;
    case 'needs_revision':
      return AppColors.reportNeedsRevision;
    default:
      return AppColors.textSecondary;
  }
}

/// Role → badge color lookup
Color roleColor(UserRole role) {
  switch (role) {
    case UserRole.superAdmin:
      return AppColors.roleSuperAdmin;
    case UserRole.admin:
      return AppColors.roleAdmin;
    case UserRole.user:
      return AppColors.roleUser;
  }
}