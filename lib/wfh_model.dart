class WfhRequest {
  final String id;
  final String location;
  final String reason;
  final String startDate;
  final String endDate;
  final String duration;
  final String status; // 'Pending' | 'Approved' | 'Rejected' | 'Cancelled'
  final String submittedDate;
  final String? approverName;
  final String? approverRole;
  final String? rejectionReason;

  const WfhRequest({
    required this.id,
    required this.location,
    required this.reason,
    required this.startDate,
    required this.endDate,
    required this.duration,
    required this.status,
    required this.submittedDate,
    this.approverName,
    this.approverRole,
    this.rejectionReason,
  });

  factory WfhRequest.fromJson(Map<String, dynamic> json) {
    final start = (json['startDate'] ?? json['start_date'] ?? '').toString();
    final end = (json['endDate'] ?? json['end_date'] ?? start).toString();
    return WfhRequest(
      id: (json['id'] ?? json['wfh_id'] ?? '').toString(),
      location: (json['location'] ?? 'Home Office').toString(),
      reason: (json['reason'] ?? '').toString(),
      startDate: start,
      endDate: end,
      duration: (json['duration'] ?? _computeDurationLabel(start, end)).toString(),
      status: (json['status'] ?? 'Pending').toString(),
      submittedDate: (json['submittedDate'] ??
              json['submitted_date'] ??
              json['created_at'] ??
              '')
          .toString(),
      approverName:
          json['approver_name']?.toString() ?? json['approved_by_name']?.toString(),
      approverRole: json['approver_role']?.toString(),
      rejectionReason: json['rejectionReason']?.toString() ??
          json['rejection_reason']?.toString(),
    );
  }

  bool get isPending {
    final s = status.toLowerCase();
    return s == 'pending' ||
        s == 'pending hr approval' ||
        s == 'pending manager approval';
  }

  static String _computeDurationLabel(String start, String end) {
    final s = DateTime.tryParse(start);
    final e = DateTime.tryParse(end);
    if (s == null || e == null) return '1 Day';
    final days = e.difference(s).inDays + 1;
    return days <= 1 ? '1 Day' : '$days Days';
  }
}

class WfhStats {
  final int usedDays;
  final int availableDays;
  final int consistencyPct;

  const WfhStats({
    this.usedDays = 0,
    this.availableDays = 20,
    this.consistencyPct = 72,
  });

  factory WfhStats.fromJson(Map<String, dynamic> json) {
    return WfhStats(
      usedDays: int.tryParse((json['usedDays'] ?? json['used_days'] ?? 0).toString()) ?? 0,
      availableDays: int.tryParse(
              (json['availableDays'] ?? json['available_days'] ?? 20).toString()) ??
          20,
      consistencyPct: int.tryParse(
              (json['consistencyPct'] ?? json['consistency_pct'] ?? 72).toString()) ??
          72,
    );
  }
}

class WfhCalendarDay {
  final int dayNum;
  final String status; // 'Approved WFH' | 'Pending WFH' | 'Office' | etc.

  const WfhCalendarDay({
    required this.dayNum,
    required this.status,
  });

  factory WfhCalendarDay.fromJson(Map<String, dynamic> json) {
    return WfhCalendarDay(
      dayNum: int.tryParse((json['dayNum'] ?? json['day_num'] ?? 1).toString()) ?? 1,
      status: (json['status'] ?? 'Office').toString(),
    );
  }
}

class WfhDashboardData {
  final List<WfhRequest> requests;
  final WfhStats stats;
  final List<WfhCalendarDay> calendarDays;
  final String? joiningDate;

  const WfhDashboardData({
    required this.requests,
    required this.stats,
    required this.calendarDays,
    this.joiningDate,
  });
}