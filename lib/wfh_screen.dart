import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import 'auth_session.dart';
import 'constants.dart';
import 'wfh_api_service.dart';
import 'wfh_model.dart';

class WfhScreen extends StatefulWidget {
  const WfhScreen({super.key});

  @override
  State<WfhScreen> createState() => _WfhScreenState();
}

class _WfhScreenState extends State<WfhScreen> {
  static const List<String> _statusFilters = [
    'All',
    'Pending',
    'Approved',
    'Rejected',
    'Cancelled',
  ];

  final TextEditingController _searchController = TextEditingController();

  WfhDashboardData _dashboard = const WfhDashboardData(
    requests: [],
    stats: WfhStats(),
    calendarDays: [],
  );
  bool _isLoading = true;
  String? _errorMessage;
  String _selectedStatus = 'All';
  String _searchQuery = '';
  String? _cancellingId;

  @override
  void initState() {
    super.initState();
    _loadWfhData();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadWfhData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final data = await WfhApiService.getMyWfh();
      if (!mounted) return;
      setState(() {
        _dashboard = data;
        _isLoading = false;
      });
    } on UnauthorizedException catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      await AuthSession.handleUnauthorized(context, message: e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  List<WfhRequest> get _filteredRequests {
    final query = _searchQuery.trim().toLowerCase();
    return _dashboard.requests.where((req) {
      final statusMatches = _selectedStatus == 'All' ||
          _matchesStatusFilter(req, _selectedStatus);
      if (!statusMatches) return false;
      if (query.isEmpty) return true;
      return req.location.toLowerCase().contains(query) ||
          req.reason.toLowerCase().contains(query) ||
          req.id.toLowerCase().contains(query) ||
          (req.approverName?.toLowerCase().contains(query) ?? false);
    }).toList();
  }

  bool _matchesStatusFilter(WfhRequest req, String filter) {
    if (filter == 'Pending') return req.isPending;
    return req.status.toLowerCase() == filter.toLowerCase();
  }

  int _countForFilter(String filter) {
    if (filter == 'All') return _dashboard.requests.length;
    return _dashboard.requests
        .where((req) => _matchesStatusFilter(req, filter))
        .length;
  }

  Future<void> _openApplyModal() async {
    final submitted = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _ApplyWfhModalSheet(),
    );
    if (!mounted || submitted != true) return;
    _showSnack('WFH request submitted successfully.');
    await _loadWfhData();
  }

  Future<void> _confirmAndCancel(WfhRequest request) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          'Cancel WFH Request?',
          style: GoogleFonts.inter(fontWeight: FontWeight.w800, color: kTextDark),
        ),
        content: Text(
          'Cancel your Work From Home request for ${request.startDate == request.endDate ? request.startDate : '${request.startDate} to ${request.endDate}'}?',
          style: GoogleFonts.inter(fontSize: 14, color: kTextMuted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(
              'Keep',
              style: GoogleFonts.inter(
                fontWeight: FontWeight.w600,
                color: kTextMuted,
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFBE123C),
              foregroundColor: Colors.white,
              elevation: 0,
            ),
            child: Text(
              'Cancel Request',
              style: GoogleFonts.inter(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _cancellingId = request.id);
    try {
      await WfhApiService.cancelWfhRequest(request.id);
      if (!mounted) return;
      setState(() => _cancellingId = null);
      _showSnack('WFH request cancelled.');
      await _loadWfhData();
    } on UnauthorizedException catch (e) {
      if (!mounted) return;
      setState(() => _cancellingId = null);
      await AuthSession.handleUnauthorized(context, message: e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() => _cancellingId = null);
      _showSnack(
        e.toString().replaceFirst('Exception: ', ''),
        isError: true,
      );
    }
  }

  void _showSnack(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: GoogleFonts.inter(fontWeight: FontWeight.w600),
        ),
        backgroundColor: isError ? const Color(0xFFBE123C) : kPrimaryGreen,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredRequests;

    return Scaffold(
      backgroundColor: kMilkWhite,
      appBar: AppBar(
        backgroundColor: kMilkWhite,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: Navigator.canPop(context)
            ? IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.arrow_back_ios_new_rounded,
                    color: kTextDark, size: 20),
              )
            : null,
        title: Text(
          'Work From Home',
          style: GoogleFonts.inter(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: kTextDark,
            letterSpacing: -0.3,
          ),
        ),
        actions: [
          IconButton(
            onPressed: _loadWfhData,
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh_rounded, color: kTextDark),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: ElevatedButton.icon(
              onPressed: _openApplyModal,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(
                'Apply',
                style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: kPrimaryGreen,
                foregroundColor: Colors.white,
                elevation: 0,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        color: kPrimaryGreen,
        onRefresh: _loadWfhData,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          slivers: [
            SliverToBoxAdapter(child: _buildStatsRow(_dashboard.stats)),
            if (_dashboard.calendarDays.isNotEmpty)
              SliverToBoxAdapter(
                child: _buildCalendarStrip(_dashboard.calendarDays),
              ),
            SliverToBoxAdapter(child: _buildSearchBar()),
            SliverToBoxAdapter(child: _buildFilterChips()),
            if (_isLoading)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: CircularProgressIndicator(color: kPrimaryGreen),
                ),
              )
            else if (_errorMessage != null)
              SliverFillRemaining(
                hasScrollBody: false,
                child: _buildErrorState(),
              )
            else if (filtered.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: _buildEmptyState(),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final req = filtered[index];
                      return _WfhRequestCard(
                        request: req,
                        isCancelling: _cancellingId == req.id,
                        onCancel: req.isPending
                            ? () => _confirmAndCancel(req)
                            : null,
                      );
                    },
                    childCount: filtered.length,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatsRow(WfhStats stats) {
    final cards = [
      (
        label: 'Used Days',
        value: '${stats.usedDays}',
        accent: kPrimaryGreen,
        bg: const Color(0xFFECFDF5),
      ),
      (
        label: 'Available',
        value: '${stats.availableDays}',
        accent: const Color(0xFF1D4ED8),
        bg: const Color(0xFFEFF6FF),
      ),
      (
        label: 'Consistency',
        value: '${stats.consistencyPct}%',
        accent: const Color(0xFFB45309),
        bg: const Color(0xFFFFFBEB),
      ),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
      child: Row(
        children: [
          for (int i = 0; i < cards.length; i++) ...[
            if (i > 0) const SizedBox(width: 10),
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: Colors.black.withValues(alpha: 0.05),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: cards[i].bg,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        cards[i].label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: cards[i].accent,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      cards[i].value,
                      style: GoogleFonts.inter(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: kTextDark,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCalendarStrip(List<WfhCalendarDay> days) {
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 0, 20, 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.black.withValues(alpha: 0.05)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.calendar_view_month_rounded,
                  size: 16, color: kPrimaryGreen),
              const SizedBox(width: 6),
              Text(
                'Monthly WFH Schedule',
                style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: kTextDark,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: days.map((day) {
              final style = _WfhStyleHelper.calendarDayStyle(day.status);
              return Container(
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: style.bg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: style.border),
                ),
                child: Text(
                  '${day.dayNum}',
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: style.text,
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 6,
            children: const [
              _LegendDot(
                label: 'Approved WFH',
                color: kPrimaryGreen,
              ),
              _LegendDot(
                label: 'Pending WFH',
                color: Color(0xFFD97706),
              ),
              _LegendDot(
                label: 'Office',
                color: kTextMuted,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      child: TextField(
        controller: _searchController,
        onChanged: (value) => setState(() => _searchQuery = value),
        style: GoogleFonts.inter(fontSize: 14, color: kTextDark),
        decoration: InputDecoration(
          hintText: 'Search by location, reason, or approver...',
          hintStyle: GoogleFonts.inter(fontSize: 14, color: kTextMuted),
          prefixIcon: const Icon(Icons.search_rounded, color: kTextMuted),
          suffixIcon: _searchQuery.isNotEmpty
              ? IconButton(
                  icon: const Icon(Icons.close_rounded, color: kTextMuted),
                  onPressed: () {
                    _searchController.clear();
                    setState(() => _searchQuery = '');
                  },
                )
              : null,
          filled: true,
          fillColor: Colors.white,
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide:
                BorderSide(color: Colors.black.withValues(alpha: 0.06)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: kPrimaryGreen, width: 1.5),
          ),
        ),
      ),
    );
  }

  Widget _buildFilterChips() {
    return SizedBox(
      height: 44,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        scrollDirection: Axis.horizontal,
        itemCount: _statusFilters.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final status = _statusFilters[index];
          final isSelected = _selectedStatus == status;
          final count = _countForFilter(status);
          return ChoiceChip(
            label: Text('$status ($count)'),
            selected: isSelected,
            onSelected: (_) => setState(() => _selectedStatus = status),
            labelStyle: GoogleFonts.inter(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: isSelected ? Colors.white : kTextDark,
            ),
            selectedColor: kPrimaryGreen,
            backgroundColor: Colors.white,
            side: BorderSide(
              color: isSelected
                  ? kPrimaryGreen
                  : Colors.black.withValues(alpha: 0.08),
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            showCheckmark: false,
          );
        },
      ),
    );
  }

  Widget _buildErrorState() {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.cloud_off_rounded,
            size: 48,
            color: Color(0xFFBE123C),
          ),
          const SizedBox(height: 12),
          Text(
            'Unable to load WFH requests',
            style: GoogleFonts.inter(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: kTextDark,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            _errorMessage ?? 'Please check your connection and try again.',
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(fontSize: 13, color: kTextMuted),
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: _loadWfhData,
            style: ElevatedButton.styleFrom(
              backgroundColor: kPrimaryGreen,
              foregroundColor: Colors.white,
            ),
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.home_work_rounded,
            size: 52,
            color: kPrimaryGreen.withValues(alpha: 0.45),
          ),
          const SizedBox(height: 12),
          Text(
            'No WFH requests found',
            style: GoogleFonts.inter(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: kTextDark,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            _searchQuery.isNotEmpty || _selectedStatus != 'All'
                ? 'Try clearing your search or status filter.'
                : 'Tap Apply above to submit a Work From Home request.',
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(fontSize: 13, color: kTextMuted),
          ),
        ],
      ),
    );
  }
}

class _WfhRequestCard extends StatelessWidget {
  final WfhRequest request;
  final bool isCancelling;
  final VoidCallback? onCancel;

  const _WfhRequestCard({
    required this.request,
    required this.isCancelling,
    this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final statusStyle = _WfhStyleHelper.statusStyle(request.status);
    final dateRangeText = request.startDate == request.endDate ||
            request.endDate.isEmpty
        ? request.startDate
        : '${request.startDate} → ${request.endDate}';

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.black.withValues(alpha: 0.05)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: statusStyle.bg,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  request.status,
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: statusStyle.text,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  request.duration,
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: kTextDark,
                  ),
                ),
              ),
              const Spacer(),
              if (request.submittedDate.isNotEmpty)
                Text(
                  request.submittedDate,
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: kTextMuted,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Icon(Icons.home_work_rounded,
                  size: 18, color: kPrimaryGreen),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  request.location,
                  style: GoogleFonts.inter(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: kTextDark,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              const Icon(Icons.calendar_today_rounded,
                  size: 13, color: kTextMuted),
              const SizedBox(width: 6),
              Text(
                dateRangeText,
                style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: kTextMuted,
                ),
              ),
            ],
          ),
          if (request.reason.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              request.reason,
              style: GoogleFonts.inter(
                fontSize: 13,
                height: 1.45,
                color: const Color(0xFF475569),
              ),
            ),
          ],
          if (request.rejectionReason != null &&
              request.rejectionReason!.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF1F2),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFFECDD3)),
              ),
              child: Text(
                'Reason: ${request.rejectionReason!}',
                style: GoogleFonts.inter(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF9F1239),
                ),
              ),
            ),
          ],
          if (request.approverName != null &&
              request.approverName!.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(Icons.verified_user_outlined,
                    size: 14, color: kTextMuted),
                const SizedBox(width: 6),
                Text(
                  request.approverRole != null &&
                          request.approverRole!.isNotEmpty
                      ? '${request.approverName} (${request.approverRole})'
                      : request.approverName!,
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: kTextMuted,
                  ),
                ),
              ],
            ),
          ],
          if (onCancel != null) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: isCancelling ? null : onCancel,
                icon: isCancelling
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.close_rounded, size: 16),
                label: Text(
                  isCancelling ? 'Cancelling...' : 'Cancel Request',
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFBE123C),
                  side: const BorderSide(color: Color(0xFFFECDD3)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ApplyWfhModalSheet extends StatefulWidget {
  const _ApplyWfhModalSheet();

  @override
  State<_ApplyWfhModalSheet> createState() => _ApplyWfhModalSheetState();
}

class _ApplyWfhModalSheetState extends State<_ApplyWfhModalSheet> {
  final _formKey = GlobalKey<FormState>();
  final _locationController = TextEditingController(text: 'Home Office');
  final _reasonController = TextEditingController();

  DateTime _startDate = DateTime.now();
  DateTime _endDate = DateTime.now();
  bool _isSubmitting = false;
  String? _errorMessage;
  List<({DateTime start, DateTime end})> _approvedLeaveRanges = const [];

  @override
  void initState() {
    super.initState();
    _loadApprovedLeaves();
  }

  bool get _hasLeaveConflict => WfhApiService.hasApprovedLeaveConflict(
        _startDate,
        _endDate,
        _approvedLeaveRanges,
      );

  Future<void> _loadApprovedLeaves() async {
    final ranges = await WfhApiService.getApprovedLeaveRanges();
    if (!mounted) return;
    setState(() {
      _approvedLeaveRanges = ranges;
      if (WfhApiService.hasApprovedLeaveConflict(_startDate, _endDate, ranges)) {
        _errorMessage =
            'Approved Leave on selected date(s). Work From Home is blocked and treated as Leave only.';
      }
    });
  }

  bool _isDateBlockedByLeave(DateTime day) {
    final d = DateTime(day.year, day.month, day.day);
    for (final r in _approvedLeaveRanges) {
      if (!d.isBefore(r.start) && !d.isAfter(r.end)) return true;
    }
    return false;
  }

  @override
  void dispose() {
    _locationController.dispose();
    _reasonController.dispose();
    super.dispose();
  }

  int get _selectedDays => _endDate.difference(_startDate).inDays + 1;

  Future<void> _pickDate({required bool isStart}) async {
    final now = DateTime.now();
    final initial = isStart ? _startDate : _endDate;
    final first = isStart
        ? DateTime(now.year, now.month, now.day)
        : DateTime(_startDate.year, _startDate.month, _startDate.day);

    DateTime safeInitial = initial.isBefore(first) ? first : initial;
    final last = DateTime(now.year + 1, 12, 31);
    while (_isDateBlockedByLeave(safeInitial) && safeInitial.isBefore(last)) {
      safeInitial = safeInitial.add(const Duration(days: 1));
    }

    final picked = await showDatePicker(
      context: context,
      initialDate: safeInitial,
      firstDate: first,
      lastDate: last,
      selectableDayPredicate: (day) => !_isDateBlockedByLeave(day),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: kPrimaryGreen,
              onPrimary: Colors.white,
              onSurface: kTextDark,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked == null || !mounted) return;
    setState(() {
      if (isStart) {
        _startDate = picked;
        if (_endDate.isBefore(_startDate)) {
          _endDate = _startDate;
        }
      } else {
        _endDate = picked;
      }
      if (_hasLeaveConflict) {
        _errorMessage =
            'Approved Leave on selected date(s). Work From Home is blocked and treated as Leave only.';
      } else {
        _errorMessage = null;
      }
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    if (WfhApiService.hasApprovedLeaveConflict(
      _startDate,
      _endDate,
      _approvedLeaveRanges,
    )) {
      setState(() {
        _errorMessage =
            'Work From Home is not accepted on dates with an Approved leave.';
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });
    final apiFmt = DateFormat('yyyy-MM-dd');

    try {
      await WfhApiService.submitWfhRequest(
        startDate: apiFmt.format(_startDate),
        endDate: apiFmt.format(_endDate),
        location: _locationController.text.trim(),
        reason: _reasonController.text.trim(),
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on UnauthorizedException catch (e) {
      if (!mounted) return;
      Navigator.of(context).pop(false);
      await AuthSession.handleUnauthorized(context, message: e.message);
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString().replaceFirst('Exception: ', '');
      setState(() {
        _isSubmitting = false;
        _errorMessage = msg;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final displayFmt = DateFormat('dd MMM yyyy');

    return Container(
      padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + bottomInset),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFCBD5E1),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Text(
                'Apply Work From Home',
                style: GoogleFonts.inter(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: kTextDark,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _DateFieldBox(
                      label: 'Start Date',
                      value: displayFmt.format(_startDate),
                      onTap: () => _pickDate(isStart: true),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _DateFieldBox(
                      label: 'End Date',
                      value: displayFmt.format(_endDate),
                      onTap: () => _pickDate(isStart: false),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFFECFDF5),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.schedule_rounded,
                        size: 16, color: kPrimaryGreen),
                    const SizedBox(width: 6),
                    Text(
                      'Duration: $_selectedDays ${_selectedDays == 1 ? 'Day' : 'Days'}',
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: kPrimaryGreen,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _locationController,
                decoration: buildInputDecoration(
                  hint: 'e.g. Home Office',
                  prefixIcon: Icons.location_on_outlined,
                ),
                validator: (value) => (value == null || value.trim().isEmpty)
                    ? 'Work location is required'
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _reasonController,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: 'Reason',
                  hintText: 'Briefly explain your WFH request...',
                  hintStyle: GoogleFonts.inter(color: kTextMuted),
                  filled: true,
                  fillColor: Colors.white,
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(
                      color: Colors.black.withValues(alpha: 0.08),
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide:
                        const BorderSide(color: kPrimaryGreen, width: 2),
                  ),
                  errorBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: const BorderSide(color: Color(0xFFBE123C)),
                  ),
                  focusedErrorBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide:
                        const BorderSide(color: Color(0xFFBE123C), width: 2),
                  ),
                ),
                validator: (value) => (value == null || value.trim().isEmpty)
                    ? 'Please enter a reason'
                    : null,
              ),
              if (_errorMessage != null) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF1F2),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFFECDD3)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.error_outline_rounded,
                        size: 16,
                        color: Color(0xFFBE123C),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _errorMessage!,
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFFBE123C),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: (_isSubmitting || _hasLeaveConflict) ? null : _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: kPrimaryGreen,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: _isSubmitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          'Submit WFH Request',
                          style: GoogleFonts.inter(fontWeight: FontWeight.w700),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DateFieldBox extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback onTap;

  const _DateFieldBox({
    required this.label,
    required this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.black.withValues(alpha: 0.1)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: GoogleFonts.inter(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: kTextMuted,
              ),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                const Icon(Icons.calendar_month_rounded,
                    size: 16, color: kPrimaryGreen),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    value,
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: kTextDark,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  final String label;
  final Color color;

  const _LegendDot({
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: GoogleFonts.inter(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: kTextMuted,
          ),
        ),
      ],
    );
  }
}

class _WfhStyleHelper {
  static ({Color text, Color bg}) statusStyle(String rawStatus) {
    final s = rawStatus.toLowerCase();
    if (s.contains('approved')) {
      return (
        text: const Color(0xFF065F46),
        bg: const Color(0xFFD1FAE5),
      );
    }
    if (s.contains('rejected')) {
      return (
        text: const Color(0xFFBE123C),
        bg: const Color(0xFFFFE4E6),
      );
    }
    if (s.contains('cancelled') || s.contains('canceled')) {
      return (
        text: const Color(0xFF475569),
        bg: const Color(0xFFF1F5F9),
      );
    }
    return (
      text: const Color(0xFF92400E),
      bg: const Color(0xFFFEF3C7),
    );
  }

  static ({Color text, Color bg, Color border}) calendarDayStyle(
      String status) {
    final s = status.toLowerCase();
    if (s.contains('approved')) {
      return (
        text: const Color(0xFF065F46),
        bg: const Color(0xFFD1FAE5),
        border: const Color(0xFF6EE7B7),
      );
    }
    if (s.contains('pending')) {
      return (
        text: const Color(0xFF92400E),
        bg: const Color(0xFFFEF3C7),
        border: const Color(0xFFFCD34D),
      );
    }
    return (
      text: kTextMuted,
      bg: const Color(0xFFF8FAFC),
      border: const Color(0xFFE2E8F0),
    );
  }
}
