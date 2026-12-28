/// Task status values used across the app.
enum TaskStatus {
  pending,
  inProgress,
  blocked,
  pendingReview,
  completed,
  cancelled;

  String get code {
    switch (this) {
      case TaskStatus.pending:
        return 'pending';
      case TaskStatus.inProgress:
        return 'in_progress';
      case TaskStatus.blocked:
        return 'blocked';
      case TaskStatus.pendingReview:
        return 'pending_review';
      case TaskStatus.completed:
        return 'completed';
      case TaskStatus.cancelled:
        return 'cancelled';
    }
  }

  String get displayTitle {
    switch (this) {
      case TaskStatus.pending:
        return 'Pending';
      case TaskStatus.inProgress:
        return 'In Progress';
      case TaskStatus.blocked:
        return 'Blocked';
      case TaskStatus.pendingReview:
        return 'Pending Review';
      case TaskStatus.completed:
        return 'Completed';
      case TaskStatus.cancelled:
        return 'Cancelled';
    }
  }

  static TaskStatus fromCode(String code) {
    switch (code.toLowerCase()) {
      case 'pending':
        return TaskStatus.pending;
      case 'in_progress':
      case 'inprogress':
        return TaskStatus.inProgress;
      case 'blocked':
        return TaskStatus.blocked;
      case 'pending_review':
      case 'pendingreview':
        return TaskStatus.pendingReview;
      case 'completed':
        return TaskStatus.completed;
      case 'cancelled':
      case 'canceled':
        return TaskStatus.cancelled;
      default:
        return TaskStatus.pending;
    }
  }

  /// Allowed next statuses for a regular user (IT Support Intern)
  /// on their own tasks.
  List<TaskStatus> get userAllowedNextStatuses {
    switch (this) {
      case TaskStatus.pending:
        return const [TaskStatus.inProgress, TaskStatus.blocked];
      case TaskStatus.inProgress:
        return const [TaskStatus.completed, TaskStatus.blocked];
      case TaskStatus.blocked:
        return const [TaskStatus.inProgress];
      default:
        return const [];
    }
  }
}