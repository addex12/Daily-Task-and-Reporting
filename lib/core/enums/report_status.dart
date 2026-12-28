/// Daily report status values.
enum ReportStatus {
  submitted,
  approved,
  rejected,
  needsRevision;

  String get code {
    switch (this) {
      case ReportStatus.submitted:
        return 'submitted';
      case ReportStatus.approved:
        return 'approved';
      case ReportStatus.rejected:
        return 'rejected';
      case ReportStatus.needsRevision:
        return 'needs_revision';
    }
  }

  String get displayTitle {
    switch (this) {
      case ReportStatus.submitted:
        return 'Submitted';
      case ReportStatus.approved:
        return 'Approved';
      case ReportStatus.rejected:
        return 'Rejected';
      case ReportStatus.needsRevision:
        return 'Needs Revision';
    }
  }

  String get shortTitle {
    switch (this) {
      case ReportStatus.submitted:
        return 'Submitted';
      case ReportStatus.approved:
        return '✓ Approved';
      case ReportStatus.rejected:
        return '✗ Rejected';
      case ReportStatus.needsRevision:
        return '⟳ Needs Revision';
    }
  }

  static ReportStatus fromCode(String code) {
    switch (code.toLowerCase()) {
      case 'submitted':
        return ReportStatus.submitted;
      case 'approved':
        return ReportStatus.approved;
      case 'rejected':
        return ReportStatus.rejected;
      case 'needs_revision':
      case 'needsrevision':
        return ReportStatus.needsRevision;
      default:
        return ReportStatus.submitted;
    }
  }
}