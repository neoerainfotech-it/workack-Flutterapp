import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import 'auth_session.dart';
import 'constants.dart';
import 'task_api_service.dart';
import 'task_model.dart';

class TasksScreen extends StatefulWidget {
  const TasksScreen({super.key});

  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  static const List<String> _statusFilters = [
    'All',
    'Todo',
    'In Progress',
    'Blocked',
    'Completed',
    'Verified',
  ];

  final TextEditingController _searchController = TextEditingController();

  List<TaskItem> _tasks = [];
  bool _isLoading = true;
  String? _errorMessage;
  String _selectedStatus = 'All';
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _loadTasks();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadTasks() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final fetched = await TaskApiService.getMyTasks();
      if (!mounted) return;
      setState(() {
        _tasks = fetched;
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

  List<TaskItem> get _filteredTasks {
    final query = _searchQuery.trim().toLowerCase();
    return _tasks.where((task) {
      final matchesStatus = _selectedStatus == 'All' ||
          (_selectedStatus == 'Verified'
              ? task.isVerified
              : task.status == _selectedStatus);
      if (!matchesStatus) return false;
      if (query.isEmpty) return true;
      return task.title.toLowerCase().contains(query) ||
          task.description.toLowerCase().contains(query) ||
          task.project.toLowerCase().contains(query) ||
          task.sprint.toLowerCase().contains(query) ||
          task.assignedByName.toLowerCase().contains(query) ||
          task.assignedByRole.toLowerCase().contains(query) ||
          task.assigneeName.toLowerCase().contains(query);
    }).toList();
  }

  int _countByStatus(String status) {
    if (status == 'All') return _tasks.length;
    if (status == 'Verified') return _tasks.where((t) => t.isVerified).length;
    return _tasks.where((t) => t.status == status).length;
  }

  void _replaceTask(TaskItem updated) {
    setState(() {
      final idx = _tasks.indexWhere((t) => t.id == updated.id);
      if (idx != -1) {
        _tasks[idx] = updated;
      }
    });
  }

  Future<void> _openTaskDetails(TaskItem task) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _TaskDetailSheet(
        task: task,
        onTaskUpdated: _replaceTask,
      ),
    );
  }

  Future<void> _openCreateTaskSheet() async {
    final created = await showModalBottomSheet<TaskItem>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _CreateTaskSheet(),
    );
    if (!mounted || created == null) return;
    setState(() {
      _tasks.insert(0, created);
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Task created'),
        backgroundColor: kPrimaryGreen,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredTasks;

    return Scaffold(
      backgroundColor: kMilkWhite,
      body: SafeArea(
        child: RefreshIndicator(
          color: kPrimaryGreen,
          onRefresh: _loadTasks,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            slivers: [
              SliverToBoxAdapter(child: _buildHeader()),
              SliverToBoxAdapter(child: _buildSummaryCards()),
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
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        return TweenAnimationBuilder<double>(
                          tween: Tween<double>(begin: 0, end: 1),
                          duration: Duration(milliseconds: 280 + (index.clamp(0, 6) * 60)),
                          curve: Curves.easeOutCubic,
                          builder: (context, val, child) {
                            return Opacity(
                              opacity: val,
                              child: Transform.translate(
                                offset: Offset(0, 14 * (1 - val)),
                                child: child,
                              ),
                            );
                          },
                          child: _TaskCard(
                            task: filtered[index],
                            onTap: () => _openTaskDetails(filtered[index]),
                          ),
                        );
                      },
                      childCount: filtered.length,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'My Tasks',
                  style: GoogleFonts.inter(
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    color: kTextDark,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${_countByStatus('Todo') + _countByStatus('In Progress')} active • ${_countByStatus('Completed')} completed',
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: kTextMuted,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: _loadTasks,
            tooltip: 'Refresh tasks',
            icon: const Icon(Icons.refresh_rounded, color: kTextDark),
          ),
          const SizedBox(width: 4),
          ElevatedButton.icon(
            onPressed: _openCreateTaskSheet,
            icon: const Icon(Icons.add_rounded, size: 18),
            label: Text(
              'New',
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: kPrimaryGreen,
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryCards() {
    final summaryItems = [
      (
        label: 'In Progress',
        count: _countByStatus('In Progress'),
        color: const Color(0xFF2563EB),
        bg: const Color(0xFFEFF6FF),
      ),
      (
        label: 'Blocked',
        count: _countByStatus('Blocked'),
        color: const Color(0xFFBE123C),
        bg: const Color(0xFFFFF1F2),
      ),
      (
        label: 'Completed',
        count: _countByStatus('Completed'),
        color: kPrimaryGreen,
        bg: const Color(0xFFECFDF5),
      ),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
      child: Row(
        children: [
          for (int i = 0; i < summaryItems.length; i++) ...[
            if (i > 0) const SizedBox(width: 10),
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.black.withValues(alpha: 0.05)),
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
                        color: summaryItems[i].bg,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        summaryItems[i].label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: summaryItems[i].color,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${summaryItems[i].count}',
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

  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      child: TextField(
        controller: _searchController,
        onChanged: (value) => setState(() => _searchQuery = value),
        style: GoogleFonts.inter(fontSize: 14, color: kTextDark),
        decoration: InputDecoration(
          hintText: 'Search by task, project, or sprint...',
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
            borderSide: BorderSide(color: Colors.black.withValues(alpha: 0.06)),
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
          final count = _countByStatus(status);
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
            'Unable to load tasks',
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
            onPressed: _loadTasks,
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
            Icons.task_alt_rounded,
            size: 52,
            color: kPrimaryGreen.withValues(alpha: 0.45),
          ),
          const SizedBox(height: 12),
          Text(
            'No matching tasks',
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
                : 'Tap New above to add your first task.',
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(fontSize: 13, color: kTextMuted),
          ),
        ],
      ),
    );
  }
}

class _TaskCard extends StatelessWidget {
  final TaskItem task;
  final VoidCallback onTap;

  const _TaskCard({
    required this.task,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final deadline = task.calculateDeadlineBadge();
    final priorityStyle = _TaskStyleHelper.priorityStyle(task.priority);
    final statusStyle = _TaskStyleHelper.statusStyle(task.status);
    final progressValue = task.progress.clamp(0, 100) / 100.0;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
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
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _PillBadge(
                      label: task.priority,
                      textColor: priorityStyle.text,
                      bgColor: priorityStyle.bg,
                    ),
                    const SizedBox(width: 6),
                    _PillBadge(
                      label: task.status,
                      textColor: statusStyle.text,
                      bgColor: statusStyle.bg,
                    ),
                    if (task.isVerified) ...[
                      const SizedBox(width: 6),
                      const _PillBadge(
                        label: 'Verified',
                        textColor: Color(0xFF065F46),
                        bgColor: Color(0xFFD1FAE5),
                      ),
                    ],
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: deadline.bgColor,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: deadline.borderColor),
                      ),
                      child: Text(
                        deadline.text,
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: deadline.textColor,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  task.title,
                  style: GoogleFonts.inter(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color:
                        task.status == 'Completed' ? kTextMuted : kTextDark,
                    decoration: task.status == 'Completed'
                        ? TextDecoration.lineThrough
                        : null,
                  ),
                ),
                if (task.description.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    task.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      height: 1.4,
                      color: const Color(0xFF64748B),
                    ),
                  ),
                ],
<<<<<<< HEAD
                if (task.assignedBy.isNotEmpty || task.assignedTo.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      if (task.assignedBy.isNotEmpty)
                        Text(
                          'Assigned by ${task.assignedBy}',
                          style: GoogleFonts.inter(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: kPrimaryGreen,
                          ),
                        ),
                      if (task.assignedTo.isNotEmpty)
                        Text(
                          '• To ${task.assignedTo}',
                          style: GoogleFonts.inter(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF475569),
                          ),
                        ),
                    ],
                  ),
=======
                if (task.assignedByName.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  _AssignerRow(task: task),
>>>>>>> 62301b2aa6568e5ac07882d2379af63e38a60f23
                ],
                if (task.status == 'Blocked' &&
                    task.blockedReason != null &&
                    task.blockedReason!.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF1F2),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFFECDD3)),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.block_rounded,
                          size: 14,
                          color: Color(0xFFBE123C),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            task.blockedReason!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF9F1239),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: progressValue,
                          minHeight: 6,
                          backgroundColor: const Color(0xFFF1F5F9),
                          valueColor: AlwaysStoppedAnimation<Color>(
                            task.status == 'Blocked'
                                ? const Color(0xFFE11D48)
                                : kPrimaryGreen,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      '${task.progress}%',
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: kTextDark,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Icon(
                      Icons.folder_outlined,
                      size: 14,
                      color: kTextMuted,
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        task.sprint.isNotEmpty
                            ? '${task.project} • ${task.sprint}'
                            : task.project,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: kTextMuted,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Icon(
                      Icons.chat_bubble_outline_rounded,
                      size: 14,
                      color: kTextMuted,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '${task.comments.length}',
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: kTextMuted,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TaskDetailSheet extends StatefulWidget {
  final TaskItem task;
  final ValueChanged<TaskItem> onTaskUpdated;

  const _TaskDetailSheet({
    required this.task,
    required this.onTaskUpdated,
  });

  @override
  State<_TaskDetailSheet> createState() => _TaskDetailSheetState();
}

class _TaskDetailSheetState extends State<_TaskDetailSheet> {
  static const List<String> _statuses = [
    'Todo',
    'In Progress',
    'Blocked',
    'Completed',
  ];

  late TaskItem _task;
  late String _selectedStatus;
  late double _progress;
  late TextEditingController _blockedReasonController;
  final TextEditingController _commentController = TextEditingController();

  bool _isSaving = false;
  bool _isVerifying = false;
  bool _isPostingComment = false;

  @override
  void initState() {
    super.initState();
    _task = widget.task;
    _selectedStatus = _task.status;
    _progress = _task.progress.clamp(0, 100).toDouble();
    _blockedReasonController =
        TextEditingController(text: _task.blockedReason ?? '');
  }

  @override
  void dispose() {
    _blockedReasonController.dispose();
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _saveTaskChanges() async {
    final blockedReason = _blockedReasonController.text.trim();
    if (_selectedStatus == 'Blocked' && blockedReason.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter a blocker reason before saving.'),
          backgroundColor: Color(0xFFBE123C),
        ),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      final statusChanged = _selectedStatus != _task.status ||
          (_selectedStatus == 'Blocked' &&
              blockedReason != (_task.blockedReason ?? ''));
      final updated = statusChanged
          ? await TaskApiService.updateTaskStatus(
              taskId: _task.id,
              status: _selectedStatus,
              progress: _progress.round(),
              blockedReason:
                  _selectedStatus == 'Blocked' ? blockedReason : null,
              clearBlockedReason: _selectedStatus != 'Blocked',
            )
          : await TaskApiService.updateTaskProgress(
              taskId: _task.id,
              progress: _progress.round(),
              status: _selectedStatus,
            );
      if (!mounted) return;
      final merged = updated.copyWith(
        assignedByName: updated.assignedByName.isNotEmpty
            ? updated.assignedByName
            : _task.assignedByName,
        assignedByRole: updated.assignedByRole.isNotEmpty
            ? updated.assignedByRole
            : _task.assignedByRole,
        assigneeName: updated.assigneeName.isNotEmpty
            ? updated.assigneeName
            : _task.assigneeName,
      );
      setState(() {
        _task = merged;
        _isSaving = false;
      });
      widget.onTaskUpdated(merged);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Task updated'),
          backgroundColor: kPrimaryGreen,
        ),
      );
    } on UnauthorizedException catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      Navigator.of(context).pop();
      await AuthSession.handleUnauthorized(context, message: e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: const Color(0xFFBE123C),
        ),
      );
    }
  }

  Future<void> _verifyTask() async {
    setState(() => _isVerifying = true);
    try {
      final updated = await TaskApiService.verifyTask(taskId: _task.id);
      if (!mounted) return;
      setState(() {
        _task = updated.isVerified ? updated : updated.copyWith(isVerified: true);
        _isVerifying = false;
      });
      widget.onTaskUpdated(_task);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Task verified'),
          backgroundColor: kPrimaryGreen,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isVerifying = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: const Color(0xFFBE123C),
        ),
      );
    }
  }

  Future<void> _submitComment() async {
    final text = _commentController.text.trim();
    if (text.isEmpty) return;

    setState(() => _isPostingComment = true);
    try {
      final comment = await TaskApiService.addComment(
        taskId: _task.id,
        message: text,
      );
      if (!mounted) return;
      final updated = _task.copyWith(
        comments: [..._task.comments, comment],
      );
      _commentController.clear();
      setState(() {
        _task = updated;
        _isPostingComment = false;
      });
      widget.onTaskUpdated(updated);
    } on UnauthorizedException catch (e) {
      if (!mounted) return;
      setState(() => _isPostingComment = false);
      Navigator.of(context).pop();
      await AuthSession.handleUnauthorized(context, message: e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isPostingComment = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: const Color(0xFFBE123C),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final deadline = _task.calculateDeadlineBadge();

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.88,
      ),
      padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + bottomInset),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SingleChildScrollView(
        child: Column(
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
            Row(
              children: [
                Text(
                  _task.id,
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: kTextMuted,
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: deadline.bgColor,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: deadline.borderColor),
                  ),
                  child: Text(
                    deadline.text,
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: deadline.textColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              _task.title,
              style: GoogleFonts.inter(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: kTextDark,
              ),
            ),
            if (_task.description.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                _task.description,
                style: GoogleFonts.inter(
                  fontSize: 14,
                  height: 1.45,
                  color: const Color(0xFF475569),
                ),
              ),
            ],
<<<<<<< HEAD
            if (_task.assignedBy.isNotEmpty ||
                _task.assignedTo.isNotEmpty ||
                _task.isVerified) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_task.assignedBy.isNotEmpty)
                      Text(
                        'Assigned By: ${_task.assignedBy}',
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: kTextDark,
                        ),
                      ),
                    if (_task.assignedTo.isNotEmpty)
                      Text(
                        'Assigned To: ${_task.assignedTo}',
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: kTextDark,
                        ),
                      ),
                    Text(
                      _task.isVerified
                          ? 'Verification: Verified${_task.verifiedBy.isNotEmpty ? ' by ${_task.verifiedBy}' : ''}'
                          : 'Verification: Pending Verification',
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: _task.isVerified
                            ? const Color(0xFF065F46)
                            : const Color(0xFFB45309),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (_task.status == 'Completed' && !_task.isVerified) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _isVerifying ? null : _verifyTask,
                  icon: _isVerifying
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: kPrimaryGreen,
                          ),
                        )
                      : const Icon(Icons.verified_outlined, size: 18),
                  label: Text(
                    _isVerifying ? 'Verifying...' : 'Verify Completed Task',
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: kPrimaryGreen,
                    side: const BorderSide(color: kPrimaryGreen),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
=======
            if (_task.assignedByName.isNotEmpty) ...[
              const SizedBox(height: 12),
              _AssignerRow(task: _task),
            ],
            if (_task.assigneeName.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Assigned to ${_task.assigneeName}',
                style: GoogleFonts.inter(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: kTextMuted,
>>>>>>> 62301b2aa6568e5ac07882d2379af63e38a60f23
                ),
              ),
            ],
            const SizedBox(height: 16),
            Text(
              'Status',
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: kTextDark,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _statuses.map((status) {
                final selected = _selectedStatus == status;
                return ChoiceChip(
                  label: Text(status),
                  selected: selected,
                  onSelected: (_) {
                    setState(() {
                      _selectedStatus = status;
                      if (status == 'Completed') _progress = 100;
                    });
                  },
                  selectedColor: kPrimaryGreen,
                  labelStyle: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: selected ? Colors.white : kTextDark,
                  ),
                  showCheckmark: false,
                );
              }).toList(),
            ),
            if (_selectedStatus == 'Blocked') ...[
              const SizedBox(height: 12),
              TextField(
                controller: _blockedReasonController,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: 'Blocker Reason',
                  hintText: 'Describe what is blocking this task...',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Progress',
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: kTextDark,
                  ),
                ),
                Text(
                  '${_progress.round()}%',
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: kPrimaryGreen,
                  ),
                ),
              ],
            ),
            Slider(
              value: _progress,
              min: 0,
              max: 100,
              divisions: 20,
              activeColor: kPrimaryGreen,
              onChanged: (value) => setState(() => _progress = value),
            ),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _isSaving ? null : _saveTaskChanges,
                style: ElevatedButton.styleFrom(
                  backgroundColor: kPrimaryGreen,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: _isSaving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        'Save Progress',
                        style: GoogleFonts.inter(fontWeight: FontWeight.w700),
                      ),
              ),
            ),
            const SizedBox(height: 20),
            const Divider(),
            const SizedBox(height: 12),
            Text(
              'Comments (${_task.comments.length})',
              style: GoogleFonts.inter(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: kTextDark,
              ),
            ),
            const SizedBox(height: 10),
            if (_task.comments.isEmpty)
              Text(
                'No comments yet.',
                style: GoogleFonts.inter(fontSize: 13, color: kTextMuted),
              )
            else
              ..._task.comments.map(
                (c) => Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            c.author,
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: kTextDark,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '• ${c.role}',
                            style: GoogleFonts.inter(
                              fontSize: 11,
                              color: kTextMuted,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            c.timestamp,
                            style: GoogleFonts.inter(
                              fontSize: 11,
                              color: kTextMuted,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        c.message,
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          color: kTextDark,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _commentController,
                    decoration: InputDecoration(
                      hintText: 'Add a status update or comment...',
                      hintStyle: GoogleFonts.inter(
                        fontSize: 13,
                        color: kTextMuted,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: _isPostingComment ? null : _submitComment,
                  style: IconButton.styleFrom(backgroundColor: kPrimaryGreen),
                  icon: _isPostingComment
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.send_rounded, color: Colors.white),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CreateTaskSheet extends StatefulWidget {
  const _CreateTaskSheet();

  @override
  State<_CreateTaskSheet> createState() => _CreateTaskSheetState();
}

class _CreateTaskSheetState extends State<_CreateTaskSheet> {
  static const List<String> _priorities = ['Urgent', 'High', 'Medium', 'Low'];

  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _projectController = TextEditingController(text: 'Workack Mobile');
  final _sprintController = TextEditingController();

  String _priority = 'Medium';
  DateTime? _dueDate;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _projectController.dispose();
    _sprintController.dispose();
    super.dispose();
  }

  Future<void> _pickDueDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueDate ?? now.add(const Duration(days: 1)),
      firstDate: now.subtract(const Duration(days: 1)),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked != null) {
      setState(() => _dueDate = picked);
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSubmitting = true);
    try {
      final created = await TaskApiService.createTask(
        title: _titleController.text,
        description: _descriptionController.text,
        priority: _priority,
        project: _projectController.text,
        sprint: _sprintController.text,
        dueDate:
            _dueDate != null ? DateFormat('yyyy-MM-dd').format(_dueDate!) : null,
      );
      if (!mounted) return;
      Navigator.of(context).pop(created);
    } on UnauthorizedException catch (e) {
      if (!mounted) return;
      Navigator.of(context).pop();
      await AuthSession.handleUnauthorized(context, message: e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: const Color(0xFFBE123C),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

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
                'Create Task',
                style: GoogleFonts.inter(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: kTextDark,
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _titleController,
                decoration: InputDecoration(
                  labelText: 'Title',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                validator: (value) => (value == null || value.trim().isEmpty)
                    ? 'Task title is required'
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _descriptionController,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: 'Description',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _projectController,
                      decoration: InputDecoration(
                        labelText: 'Project',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _sprintController,
                      decoration: InputDecoration(
                        labelText: 'Sprint (optional)',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'Priority',
                style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: kTextDark,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: _priorities.map((p) {
                  final selected = _priority == p;
                  return ChoiceChip(
                    label: Text(p),
                    selected: selected,
                    onSelected: (_) => setState(() => _priority = p),
                    selectedColor: kPrimaryGreen,
                    labelStyle: GoogleFonts.inter(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: selected ? Colors.white : kTextDark,
                    ),
                    showCheckmark: false,
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _pickDueDate,
                icon: const Icon(Icons.calendar_today_rounded, size: 16),
                label: Text(
                  _dueDate == null
                      ? 'Pick Due Date'
                      : 'Due: ${DateFormat('MMM dd, yyyy').format(_dueDate!)}',
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _isSubmitting ? null : _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: kPrimaryGreen,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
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
                          'Create Task',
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

class _AssignerRow extends StatelessWidget {
  final TaskItem task;

  const _AssignerRow({required this.task});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 24,
          height: 24,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: kPrimaryGreen.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          child: Text(
            task.assignerInitials,
            style: GoogleFonts.inter(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              color: kPrimaryGreen,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: 'by ${task.assignedByName}',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: kTextDark,
                  ),
                ),
                if (task.assignedByRole.isNotEmpty)
                  TextSpan(
                    text: ' • ${task.assignedByRole}',
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: kTextMuted,
                    ),
                  ),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

class _PillBadge extends StatelessWidget {
  final String label;
  final Color textColor;
  final Color bgColor;

  const _PillBadge({
    required this.label,
    required this.textColor,
    required this.bgColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: GoogleFonts.inter(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: textColor,
        ),
      ),
    );
  }
}

class _TaskStyleHelper {
  static ({Color text, Color bg}) priorityStyle(String priority) {
    switch (priority) {
      case 'Urgent':
        return (
          text: const Color(0xFFBE123C),
          bg: const Color(0xFFFFE4E6),
        );
      case 'High':
        return (
          text: const Color(0xFFB45309),
          bg: const Color(0xFFFEF3C7),
        );
      case 'Low':
        return (
          text: const Color(0xFF475569),
          bg: const Color(0xFFF1F5F9),
        );
      default:
        return (
          text: const Color(0xFF1D4ED8),
          bg: const Color(0xFFDBEAFE),
        );
    }
  }

  static ({Color text, Color bg}) statusStyle(String status) {
    switch (status) {
      case 'Completed':
        return (
          text: const Color(0xFF065F46),
          bg: const Color(0xFFD1FAE5),
        );
      case 'In Progress':
        return (
          text: const Color(0xFF1D4ED8),
          bg: const Color(0xFFEFF6FF),
        );
      case 'Blocked':
        return (
          text: const Color(0xFFBE123C),
          bg: const Color(0xFFFFF1F2),
        );
      default:
        return (
          text: const Color(0xFF475569),
          bg: const Color(0xFFF1F5F9),
        );
    }
  }
}