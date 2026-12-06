import 'dart:async';

import 'package:flutter/material.dart';

import 'package:eva/data/task_repository.dart';
import 'package:eva/models/eva_task.dart';
import 'package:eva/services/notification_service.dart';

void main() {
  runApp(const EvaApp());
}

class EvaColors {
  static const background = Color(0xFFF9F9FD);
  static const ink = Color(0xFF16182B);
  static const muted = Color(0xFF77798D);
  static const subtle = Color(0xFF828398);
  static const indigo = Color(0xFF7164EF);
  static const indigoDark = Color(0xFF5F50D8);
  static const lavender = Color(0xFFE5DDFD);
  static const lavenderLight = Color(0xFFF1EEFF);
  static const green = Color(0xFF2F9C73);
  static const greenLight = Color(0xFFE7F6EF);
  static const red = Color(0xFFD25B68);
  static const redLight = Color(0xFFFFECEF);
  static const amber = Color(0xFFC88B2A);
  static const amberLight = Color(0xFFFFF5DF);
  static const border = Color(0xFFE9E8F0);
}

class EvaApp extends StatefulWidget {
  const EvaApp({super.key});

  @override
  State<EvaApp> createState() => _EvaAppState();
}

class _EvaAppState extends State<EvaApp> {
  final _navigatorKey = GlobalKey<NavigatorState>();
  bool _showWelcome = true;
  bool _showAccountAccess = false;
  int _selectedTab = 0;
  late TaskRepository _repository;
  final _notificationService = NotificationService.instance;
  int _pendingSyncCount = 0;
  late List<EvaTask> _tasks;

  @override
  void initState() {
    super.initState();
    final today = _dateOnly(DateTime.now());
    _tasks = _sampleTasks(today);
    _repository = MemoryTaskRepository(accountId: 'demo-account');
    unawaited(_loadRepository());
    unawaited(_notificationService.initialize());
  }

  List<EvaTask> _sampleTasks(DateTime today) {
    return [
      EvaTask(
        id: 'welcome-task',
        title: 'Review project proposal',
        notes: 'Look over the final scope before the team sync.',
        dueDate: today,
        priority: TaskPriority.medium,
        completed: true,
      ),
      EvaTask(
        id: 'analytics-report',
        title: 'Submit Big Data Analytics report',
        notes: 'Attach the final PDF and double-check the references.',
        dueDate: DateTime(today.year, today.month, today.day, 17),
        priority: TaskPriority.high,
        reminder: DateTime(today.year, today.month, today.day, 15),
      ),
      EvaTask(
        id: 'research-notes',
        title: 'Finish UX research notes',
        dueDate: today,
        priority: TaskPriority.low,
      ),
      EvaTask(
        id: 'gym-membership',
        title: 'Renew gym membership',
        dueDate: today.subtract(const Duration(days: 1)),
        priority: TaskPriority.high,
      ),
      EvaTask(
        id: 'team-sync',
        title: 'Prepare notes for team sync',
        dueDate: today.add(const Duration(days: 1)),
        priority: TaskPriority.medium,
        reminder: DateTime(today.year, today.month, today.day + 1, 9),
      ),
      EvaTask(
        id: 'book-flights',
        title: 'Book flights for summer break',
        dueDate: today.add(const Duration(days: 4)),
        priority: TaskPriority.low,
      ),
    ];
  }

  Future<void> _loadRepository() async {
    try {
      final repository = await TaskRepository.create(accountId: 'demo-account');
      final storedTasks = await repository.loadTasks();
      if (storedTasks.isEmpty) {
        await repository.seedTasks(_tasks);
      } else {
        _tasks = storedTasks;
      }
      final pendingSyncCount = await repository.pendingSyncCount();
      if (!mounted) return;
      setState(() {
        _repository = repository;
        _pendingSyncCount = pendingSyncCount;
      });
    } catch (_) {
      // The in-memory repository keeps the preview usable if local storage is unavailable.
    }
  }

  Future<void> _refreshSyncStatus() async {
    final pendingSyncCount = await _repository.pendingSyncCount();
    if (mounted) {
      setState(() => _pendingSyncCount = pendingSyncCount);
    }
  }

  void _openAccountAccess() {
    setState(() {
      _showAccountAccess = true;
    });
  }

  void _enterApp() {
    setState(() {
      _showWelcome = false;
      _showAccountAccess = false;
    });
  }

  void _toggleTask(EvaTask task) {
    final updatedTask = task.copyWith(completed: !task.completed);
    setState(() {
      final index = _tasks.indexWhere((item) => item.id == task.id);
      if (index != -1) {
        _tasks[index] = updatedTask;
      }
    });
    unawaited(_persistTask(updatedTask));
  }

  void _saveTask(EvaTask task) {
    setState(() {
      final index = _tasks.indexWhere((item) => item.id == task.id);
      if (index == -1) {
        _tasks = [..._tasks, task];
      } else {
        _tasks[index] = task;
      }
    });
    unawaited(_persistTask(task));
  }

  void _deleteTask(EvaTask task) {
    setState(() {
      _tasks.removeWhere((item) => item.id == task.id);
    });
    unawaited(_deletePersistedTask(task));
  }

  Future<void> _persistTask(EvaTask task) async {
    await _repository.saveTask(task);
    try {
      if (task.completed || task.reminder == null) {
        await _notificationService.cancel(task.id);
      } else if (await _notificationService.requestPermission()) {
        await _notificationService.schedule(task);
      }
    } catch (_) {
      // A denied notification permission must not block saving the task locally.
    }
    await _refreshSyncStatus();
  }

  Future<void> _deletePersistedTask(EvaTask task) async {
    await _repository.deleteTask(task);
    try {
      await _notificationService.cancel(task.id);
    } catch (_) {
      // A notification cleanup failure must not undo a local delete.
    }
    await _refreshSyncStatus();
  }

  void _showTaskEditor({EvaTask? task, DateTime? selectedDate}) {
    showModalBottomSheet<void>(
      // The app state sits above MaterialApp, so use the navigator context to
      // inherit MaterialLocalizations and the app theme correctly.
      context: _navigatorKey.currentState!.overlay!.context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => TaskEditorSheet(
        task: task,
        selectedDate: selectedDate,
        onSave: _saveTask,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'eva.',
      debugShowCheckedModeBanner: false,
      navigatorKey: _navigatorKey,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: EvaColors.background,
        colorScheme:
            ColorScheme.fromSeed(
              seedColor: EvaColors.indigo,
              brightness: Brightness.light,
            ).copyWith(
              primary: EvaColors.indigo,
              onPrimary: Colors.white,
              surface: Colors.white,
            ),
        textTheme: const TextTheme(
          displaySmall: TextStyle(
            color: EvaColors.ink,
            fontSize: 32,
            fontWeight: FontWeight.w800,
            letterSpacing: -1.2,
          ),
          headlineSmall: TextStyle(
            color: EvaColors.ink,
            fontSize: 25,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.7,
          ),
          titleLarge: TextStyle(
            color: EvaColors.ink,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
          titleMedium: TextStyle(
            color: EvaColors.ink,
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
          bodyLarge: TextStyle(
            color: EvaColors.ink,
            fontSize: 15,
            height: 1.45,
          ),
          bodyMedium: TextStyle(
            color: EvaColors.muted,
            fontSize: 13,
            height: 1.4,
          ),
          labelLarge: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 16,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(15),
            borderSide: const BorderSide(color: EvaColors.border),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(15),
            borderSide: const BorderSide(color: EvaColors.border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(15),
            borderSide: const BorderSide(color: EvaColors.indigo, width: 1.5),
          ),
        ),
      ),
      home: _showWelcome
          ? (_showAccountAccess
                ? AccountAccessScreen(
                    onBack: () => setState(() => _showAccountAccess = false),
                    onContinue: _enterApp,
                  )
                : WelcomeScreen(
                    onCreateAccount: _openAccountAccess,
                    onExplore: _enterApp,
                  ))
          : MainShell(
              tasks: _tasks,
              selectedTab: _selectedTab,
              onTabChanged: (index) => setState(() => _selectedTab = index),
              onToggleTask: _toggleTask,
              onEditTask: (task) => _showTaskEditor(task: task),
              onAddTask: ({DateTime? date}) =>
                  _showTaskEditor(selectedDate: date),
              onDeleteTask: _deleteTask,
              pendingSyncCount: _pendingSyncCount,
            ),
    );
  }
}

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({
    required this.onCreateAccount,
    required this.onExplore,
    super.key,
  });

  final VoidCallback onCreateAccount;
  final VoidCallback onExplore;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            Positioned(
              top: -110,
              right: -80,
              child: _GlowOrb(color: EvaColors.lavender, size: 280),
            ),
            Positioned(
              bottom: -160,
              left: -100,
              child: _GlowOrb(color: const Color(0xFFE9E6FF), size: 300),
            ),
            SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(26, 34, 26, 26),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const EvaBrand(),
                    const SizedBox(height: 62),
                    Container(
                      width: 76,
                      height: 76,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [EvaColors.indigo, Color(0xFF9B7CF8)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(25),
                        boxShadow: [
                          BoxShadow(
                            color: EvaColors.indigo.withValues(alpha: 0.24),
                            blurRadius: 22,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.check_rounded,
                        color: Colors.white,
                        size: 42,
                      ),
                    ),
                    const SizedBox(height: 28),
                    Text(
                      'Make space for\nwhat matters.',
                      style: Theme.of(context).textTheme.displaySmall,
                    ),
                    const SizedBox(height: 15),
                    const Text(
                      'EVA keeps your tasks, deadlines, and next steps together so your day feels lighter.',
                      style: TextStyle(
                        color: EvaColors.muted,
                        fontSize: 16,
                        height: 1.55,
                      ),
                    ),
                    const SizedBox(height: 38),
                    const _WelcomeFeature(
                      icon: Icons.wb_sunny_outlined,
                      title: 'Know what needs attention',
                      description: 'A calm Today view for your priorities.',
                    ),
                    const _WelcomeFeature(
                      icon: Icons.notifications_none_rounded,
                      title: 'Remember the important things',
                      description: 'Helpful reminders before deadlines arrive.',
                    ),
                    const _WelcomeFeature(
                      icon: Icons.cloud_off_outlined,
                      title: 'Keep moving offline',
                      description:
                          'Your progress stays with you, wherever you are.',
                    ),
                    const SizedBox(height: 42),
                    _PrimaryButton(
                      label: 'Create your account',
                      onPressed: onCreateAccount,
                      icon: Icons.arrow_forward_rounded,
                    ),
                    const SizedBox(height: 13),
                    Center(
                      child: TextButton(
                        onPressed: onExplore,
                        child: const Text('Explore the dashboard'),
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Center(
                      child: Text(
                        'Simple planning for busy minds.',
                        style: TextStyle(color: EvaColors.subtle, fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class AccountAccessScreen extends StatefulWidget {
  const AccountAccessScreen({
    required this.onBack,
    required this.onContinue,
    super.key,
  });

  final VoidCallback onBack;
  final VoidCallback onContinue;

  @override
  State<AccountAccessScreen> createState() => _AccountAccessScreenState();
}

class _AccountAccessScreenState extends State<AccountAccessScreen> {
  bool _isCreateMode = true;
  bool _hidePassword = true;
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _continue() {
    if (_emailController.text.trim().isEmpty ||
        _passwordController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter an email and password to continue.'),
        ),
      );
      return;
    }
    widget.onContinue();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          onPressed: widget.onBack,
          icon: const Icon(Icons.arrow_back_rounded),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(26, 26, 26, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const EvaBrand(),
              const SizedBox(height: 52),
              Text(
                _isCreateMode ? 'Start with a clearer day.' : 'Welcome back.',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 10),
              Text(
                _isCreateMode
                    ? 'Create your EVA account and take your first task off your mind.'
                    : 'Sign in to pick up right where you left off.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 31),
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: EvaColors.lavenderLight,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    _AccessToggle(
                      label: 'Create account',
                      selected: _isCreateMode,
                      onPressed: () => setState(() => _isCreateMode = true),
                    ),
                    _AccessToggle(
                      label: 'Sign in',
                      selected: !_isCreateMode,
                      onPressed: () => setState(() => _isCreateMode = false),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 28),
              const _FieldLabel(label: 'Email address'),
              const SizedBox(height: 8),
              TextField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  hintText: 'you@example.com',
                  prefixIcon: Icon(Icons.mail_outline_rounded),
                ),
              ),
              const SizedBox(height: 18),
              const _FieldLabel(label: 'Password'),
              const SizedBox(height: 8),
              TextField(
                controller: _passwordController,
                obscureText: _hidePassword,
                decoration: InputDecoration(
                  hintText: 'At least 8 characters',
                  prefixIcon: const Icon(Icons.lock_outline_rounded),
                  suffixIcon: IconButton(
                    onPressed: () =>
                        setState(() => _hidePassword = !_hidePassword),
                    icon: Icon(
                      _hidePassword
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                  ),
                ),
              ),
              if (!_isCreateMode)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Password recovery will be connected to Supabase.',
                        ),
                      ),
                    ),
                    child: const Text('Forgot password?'),
                  ),
                )
              else
                const SizedBox(height: 16),
              _PrimaryButton(
                label: _isCreateMode ? 'Create account' : 'Sign in',
                onPressed: _continue,
                icon: Icons.arrow_forward_rounded,
              ),
              const SizedBox(height: 15),
              const Center(
                child: Text(
                  'By continuing, you agree to keep your EVA account secure.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: EvaColors.subtle,
                    fontSize: 11,
                    height: 1.4,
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

class MainShell extends StatelessWidget {
  const MainShell({
    required this.tasks,
    required this.selectedTab,
    required this.onTabChanged,
    required this.onToggleTask,
    required this.onEditTask,
    required this.onAddTask,
    required this.onDeleteTask,
    required this.pendingSyncCount,
    super.key,
  });

  final List<EvaTask> tasks;
  final int selectedTab;
  final ValueChanged<int> onTabChanged;
  final ValueChanged<EvaTask> onToggleTask;
  final ValueChanged<EvaTask> onEditTask;
  final void Function({DateTime? date}) onAddTask;
  final ValueChanged<EvaTask> onDeleteTask;
  final int pendingSyncCount;

  @override
  Widget build(BuildContext context) {
    final views = [
      TodayView(
        tasks: tasks,
        onToggleTask: onToggleTask,
        onEditTask: onEditTask,
      ),
      TasksView(
        tasks: tasks,
        onToggleTask: onToggleTask,
        onEditTask: onEditTask,
      ),
      CalendarView(
        tasks: tasks,
        onToggleTask: onToggleTask,
        onEditTask: onEditTask,
        onAddTask: onAddTask,
      ),
      SettingsView(pendingSyncCount: pendingSyncCount),
    ];

    return Scaffold(
      body: views[selectedTab],
      floatingActionButton: selectedTab < 3
          ? FloatingActionButton.extended(
              onPressed: () => onAddTask(),
              backgroundColor: EvaColors.indigo,
              foregroundColor: Colors.white,
              elevation: 5,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add task'),
            )
          : null,
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      bottomNavigationBar: NavigationBar(
        selectedIndex: selectedTab,
        onDestinationSelected: onTabChanged,
        backgroundColor: Colors.white,
        elevation: 0,
        height: 74,
        indicatorColor: EvaColors.lavender,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.wb_sunny_outlined),
            selectedIcon: Icon(Icons.wb_sunny_rounded),
            label: 'Today',
          ),
          NavigationDestination(
            icon: Icon(Icons.checklist_rounded),
            selectedIcon: Icon(Icons.checklist_rounded),
            label: 'Tasks',
          ),
          NavigationDestination(
            icon: Icon(Icons.calendar_month_outlined),
            selectedIcon: Icon(Icons.calendar_month_rounded),
            label: 'Calendar',
          ),
          NavigationDestination(
            icon: Icon(Icons.tune_rounded),
            selectedIcon: Icon(Icons.tune_rounded),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}

class TodayView extends StatelessWidget {
  const TodayView({
    required this.tasks,
    required this.onToggleTask,
    required this.onEditTask,
    super.key,
  });

  final List<EvaTask> tasks;
  final ValueChanged<EvaTask> onToggleTask;
  final ValueChanged<EvaTask> onEditTask;

  @override
  Widget build(BuildContext context) {
    final today = _dateOnly(DateTime.now());
    final todayTasks = tasks
        .where((task) => _isSameDay(task.dueDate, today))
        .toList();
    final overdue = tasks
        .where((task) => task.dueDate.isBefore(today) && !task.completed)
        .toList();
    final completedToday = todayTasks.where((task) => task.completed).length;
    final progress = todayTasks.isEmpty
        ? 0.0
        : completedToday / todayTasks.length;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 18, 22, 112),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _TopBar(),
            const SizedBox(height: 31),
            Text(_fullDate(today).toUpperCase(), style: _eyebrowStyle),
            const SizedBox(height: 7),
            Text(
              'Good morning!',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 4),
            const Text(
              "Let's make today productive.",
              style: TextStyle(color: EvaColors.muted, fontSize: 14),
            ),
            const SizedBox(height: 22),
            _ProgressCard(
              progress: progress,
              completed: completedToday,
              total: todayTasks.length,
            ),
            const SizedBox(height: 27),
            if (overdue.isNotEmpty) ...[
              _SectionHeading(
                title: 'Needs attention',
                count: overdue.length,
                color: EvaColors.red,
              ),
              const SizedBox(height: 10),
              ...overdue.map(
                (task) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: TaskCard(
                    task: task,
                    onToggle: () => onToggleTask(task),
                    onTap: () => onEditTask(task),
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ],
            _SectionHeading(
              title: 'Today',
              count: todayTasks.length,
              color: EvaColors.indigo,
            ),
            const SizedBox(height: 10),
            if (todayTasks.isEmpty)
              const _EmptyState(
                icon: Icons.wb_sunny_outlined,
                title: 'A clear day ahead',
                description:
                    'Add a task whenever something important comes up.',
              )
            else
              ...todayTasks.map(
                (task) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: TaskCard(
                    task: task,
                    onToggle: () => onToggleTask(task),
                    onTap: () => onEditTask(task),
                  ),
                ),
              ),
            const SizedBox(height: 19),
            _InsightCard(
              completed: completedToday,
              remaining: todayTasks.length - completedToday,
            ),
          ],
        ),
      ),
    );
  }
}

class TasksView extends StatefulWidget {
  const TasksView({
    required this.tasks,
    required this.onToggleTask,
    required this.onEditTask,
    super.key,
  });

  final List<EvaTask> tasks;
  final ValueChanged<EvaTask> onToggleTask;
  final ValueChanged<EvaTask> onEditTask;

  @override
  State<TasksView> createState() => _TasksViewState();
}

class _TasksViewState extends State<TasksView> {
  String _filter = 'All';
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final today = _dateOnly(DateTime.now());
    final query = _searchController.text.toLowerCase();
    final filtered = widget.tasks.where((task) {
      final matchesSearch = task.title.toLowerCase().contains(query);
      final matchesFilter = switch (_filter) {
        'Completed' => task.completed,
        'Overdue' => task.dueDate.isBefore(today) && !task.completed,
        'Upcoming' => task.dueDate.isAfter(today) && !task.completed,
        _ => true,
      };
      return matchesSearch && matchesFilter;
    }).toList()..sort((a, b) => a.dueDate.compareTo(b.dueDate));

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 18, 22, 112),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _TopBar(),
            const SizedBox(height: 31),
            Text(
              'Your tasks',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 5),
            const Text(
              'Everything you are carrying, in one place.',
              style: TextStyle(color: EvaColors.muted, fontSize: 14),
            ),
            const SizedBox(height: 21),
            TextField(
              controller: _searchController,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                hintText: 'Search tasks',
                prefixIcon: Icon(Icons.search_rounded),
              ),
            ),
            const SizedBox(height: 15),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: ['All', 'Upcoming', 'Overdue', 'Completed'].map((
                  filter,
                ) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: _FilterChip(
                      label: filter,
                      selected: _filter == filter,
                      onPressed: () => setState(() => _filter = filter),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 21),
            if (filtered.isEmpty)
              const _EmptyState(
                icon: Icons.filter_alt_off_outlined,
                title: 'Nothing here yet',
                description: 'Try another filter or add a new task.',
              )
            else
              ...filtered.map(
                (task) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: TaskCard(
                    task: task,
                    onToggle: () => widget.onToggleTask(task),
                    onTap: () => widget.onEditTask(task),
                    showDate: true,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class CalendarView extends StatefulWidget {
  const CalendarView({
    required this.tasks,
    required this.onToggleTask,
    required this.onEditTask,
    required this.onAddTask,
    super.key,
  });

  final List<EvaTask> tasks;
  final ValueChanged<EvaTask> onToggleTask;
  final ValueChanged<EvaTask> onEditTask;
  final void Function({DateTime? date}) onAddTask;

  @override
  State<CalendarView> createState() => _CalendarViewState();
}

class _CalendarViewState extends State<CalendarView> {
  late DateTime _month;
  late DateTime _selectedDate;

  @override
  void initState() {
    super.initState();
    _selectedDate = _dateOnly(DateTime.now());
    _month = DateTime(_selectedDate.year, _selectedDate.month);
  }

  void _changeMonth(int amount) {
    setState(() {
      _month = DateTime(_month.year, _month.month + amount);
    });
  }

  @override
  Widget build(BuildContext context) {
    final days = _calendarDays(_month);
    final selectedTasks = widget.tasks
        .where((task) => _isSameDay(task.dueDate, _selectedDate))
        .toList();

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 18, 22, 112),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _TopBar(),
            const SizedBox(height: 31),
            Text(
              'Plan ahead',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 5),
            const Text(
              'See your commitments at a glance.',
              style: TextStyle(color: EvaColors.muted, fontSize: 14),
            ),
            const SizedBox(height: 21),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
              decoration: _cardDecoration(),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IconButton(
                        onPressed: () => _changeMonth(-1),
                        icon: const Icon(Icons.chevron_left_rounded),
                      ),
                      Text(
                        _monthName(_month),
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      IconButton(
                        onPressed: () => _changeMonth(1),
                        icon: const Icon(Icons.chevron_right_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: _weekdayLabels
                        .map(
                          (label) => SizedBox(
                            width: 32,
                            child: Center(
                              child: Text(label, style: _calendarLabelStyle),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                  const SizedBox(height: 10),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: days.length,
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 7,
                          mainAxisExtent: 46,
                        ),
                    itemBuilder: (context, index) {
                      final day = days[index];
                      final inMonth = day.month == _month.month;
                      final selected = _isSameDay(day, _selectedDate);
                      final isToday = _isSameDay(day, DateTime.now());
                      final hasTasks = widget.tasks.any(
                        (task) => _isSameDay(task.dueDate, day),
                      );
                      return GestureDetector(
                        onTap: inMonth
                            ? () => setState(() => _selectedDate = day)
                            : null,
                        child: Center(
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: selected
                                  ? EvaColors.indigo
                                  : Colors.transparent,
                              shape: BoxShape.circle,
                              border: isToday && !selected
                                  ? Border.all(
                                      color: EvaColors.indigo,
                                      width: 1.2,
                                    )
                                  : null,
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  '${day.day}',
                                  style: TextStyle(
                                    color: inMonth
                                        ? (selected
                                              ? Colors.white
                                              : EvaColors.ink)
                                        : EvaColors.border,
                                    fontSize: 12,
                                    fontWeight: selected || isToday
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                  ),
                                ),
                                if (hasTasks)
                                  Container(
                                    width: 4,
                                    height: 4,
                                    margin: const EdgeInsets.only(top: 2),
                                    decoration: BoxDecoration(
                                      color: selected
                                          ? Colors.white
                                          : EvaColors.indigo,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 25),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  _dateLabel(_selectedDate),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                TextButton.icon(
                  onPressed: () => widget.onAddTask(date: _selectedDate),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Add task'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (selectedTasks.isEmpty)
              const _EmptyState(
                icon: Icons.event_available_outlined,
                title: 'Nothing scheduled',
                description: 'This day has room for something new.',
              )
            else
              ...selectedTasks.map(
                (task) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: TaskCard(
                    task: task,
                    onToggle: () => widget.onToggleTask(task),
                    onTap: () => widget.onEditTask(task),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class SettingsView extends StatefulWidget {
  const SettingsView({required this.pendingSyncCount, super.key});

  final int pendingSyncCount;

  @override
  State<SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends State<SettingsView> {
  bool _notificationsEnabled = true;
  bool _dailySummary = true;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 18, 22, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _TopBar(),
            const SizedBox(height: 31),
            Text('Settings', style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 5),
            const Text(
              'Make EVA work the way you do.',
              style: TextStyle(color: EvaColors.muted, fontSize: 14),
            ),
            const SizedBox(height: 22),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: _cardDecoration(),
              child: Row(
                children: [
                  const CircleAvatar(
                    radius: 27,
                    backgroundColor: EvaColors.lavender,
                    child: Text(
                      'A',
                      style: TextStyle(
                        color: EvaColors.indigoDark,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 13),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Alex Morgan',
                          style: TextStyle(
                            color: EvaColors.ink,
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                        ),
                        SizedBox(height: 3),
                        Text(
                          'alex@example.com',
                          style: TextStyle(
                            color: EvaColors.muted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => _showComingSoon(context),
                    icon: const Icon(
                      Icons.chevron_right_rounded,
                      color: EvaColors.subtle,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 25),
            const _SettingsSectionLabel(label: 'SYNC STATUS'),
            const SizedBox(height: 9),
            Container(
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                color: widget.pendingSyncCount == 0
                    ? EvaColors.greenLight
                    : EvaColors.amberLight,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Icon(Icons.cloud_upload_outlined, color: EvaColors.amber),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Saved locally',
                          style: TextStyle(
                            color: EvaColors.ink,
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                        SizedBox(height: 3),
                        Text(
                          widget.pendingSyncCount == 0
                              ? 'All changes are ready to sync.'
                              : '${widget.pendingSyncCount} change${widget.pendingSyncCount == 1 ? '' : 's'} waiting to sync.',
                          style: TextStyle(
                            color: EvaColors.muted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    widget.pendingSyncCount == 0
                        ? Icons.check_circle_rounded
                        : Icons.sync_problem_rounded,
                    color: widget.pendingSyncCount == 0
                        ? EvaColors.green
                        : EvaColors.amber,
                    size: 20,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 25),
            const _SettingsSectionLabel(label: 'NOTIFICATIONS'),
            const SizedBox(height: 9),
            _SettingsTile(
              icon: Icons.notifications_none_rounded,
              title: 'Task reminders',
              subtitle: 'Allow EVA to remind you before deadlines.',
              trailing: Switch(
                value: _notificationsEnabled,
                onChanged: (value) =>
                    setState(() => _notificationsEnabled = value),
              ),
            ),
            const SizedBox(height: 9),
            _SettingsTile(
              icon: Icons.wb_sunny_outlined,
              title: 'Daily summary',
              subtitle: 'A gentle look at what is ahead.',
              trailing: Switch(
                value: _dailySummary,
                onChanged: (value) => setState(() => _dailySummary = value),
              ),
            ),
            const SizedBox(height: 25),
            const _SettingsSectionLabel(label: 'ACCOUNT'),
            const SizedBox(height: 9),
            _SettingsTile(
              icon: Icons.person_outline_rounded,
              title: 'Profile',
              subtitle: 'Update your name and email.',
              trailing: const Icon(
                Icons.chevron_right_rounded,
                color: EvaColors.subtle,
              ),
              onTap: () => _showComingSoon(context),
            ),
            const SizedBox(height: 9),
            _SettingsTile(
              icon: Icons.help_outline_rounded,
              title: 'Help and feedback',
              subtitle: 'Get support when you need it.',
              trailing: const Icon(
                Icons.chevron_right_rounded,
                color: EvaColors.subtle,
              ),
              onTap: () => _showComingSoon(context),
            ),
            const SizedBox(height: 20),
            TextButton(
              onPressed: () => _showComingSoon(context),
              style: TextButton.styleFrom(foregroundColor: EvaColors.red),
              child: const Text('Delete account'),
            ),
          ],
        ),
      ),
    );
  }

  void _showComingSoon(BuildContext context) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('This setting will be connected in the next build.'),
      ),
    );
  }
}

class TaskEditorSheet extends StatefulWidget {
  const TaskEditorSheet({
    required this.onSave,
    this.task,
    this.selectedDate,
    super.key,
  });

  final EvaTask? task;
  final DateTime? selectedDate;
  final ValueChanged<EvaTask> onSave;

  @override
  State<TaskEditorSheet> createState() => _TaskEditorSheetState();
}

class _TaskEditorSheetState extends State<TaskEditorSheet> {
  late final TextEditingController _titleController;
  late final TextEditingController _notesController;
  late DateTime _dueDate;
  late TaskPriority _priority;
  DateTime? _reminder;
  bool _hasReminder = false;

  @override
  void initState() {
    super.initState();
    final task = widget.task;
    _titleController = TextEditingController(text: task?.title ?? '');
    _notesController = TextEditingController(text: task?.notes ?? '');
    _dueDate =
        task?.dueDate ?? widget.selectedDate ?? _dateOnly(DateTime.now());
    _priority = task?.priority ?? TaskPriority.medium;
    _reminder = task?.reminder;
    _hasReminder = task?.reminder != null;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final date = await showDatePicker(
      context: context,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 730)),
      initialDate: _dueDate,
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: Theme.of(context).colorScheme
              .copyWith(primary: EvaColors.indigo),
        ),
        child: child!,
      ),
    );
    if (date != null) {
      setState(
        () => _dueDate = DateTime(
          date.year,
          date.month,
          date.day,
          _dueDate.hour,
          _dueDate.minute,
        ),
      );
    }
  }

  Future<void> _pickReminder() async {
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(
        _reminder ?? DateTime.now().add(const Duration(hours: 1)),
      ),
    );
    if (time != null) {
      setState(() {
        _reminder = DateTime(
          _dueDate.year,
          _dueDate.month,
          _dueDate.day,
          time.hour,
          time.minute,
        );
        _hasReminder = true;
      });
    }
  }

  void _save() {
    if (_titleController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Give your task a title first.')),
      );
      return;
    }
    final task = EvaTask(
      id: widget.task?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
      title: _titleController.text.trim(),
      notes: _notesController.text.trim(),
      dueDate: _dueDate,
      priority: _priority,
      reminder: _hasReminder ? _reminder : null,
      completed: widget.task?.completed ?? false,
    );
    widget.onSave(task);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return Container(
      padding: EdgeInsets.fromLTRB(22, 10, 22, bottomInset + 22),
      decoration: const BoxDecoration(
        color: EvaColors.background,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: EvaColors.border,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 22),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  widget.task == null ? 'Add a task' : 'Edit task',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 19),
            const _FieldLabel(label: 'Task title'),
            const SizedBox(height: 8),
            TextField(
              controller: _titleController,
              autofocus: false,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                hintText: 'What needs to get done?',
              ),
            ),
            const SizedBox(height: 17),
            const _FieldLabel(label: 'Notes  ·  Optional'),
            const SizedBox(height: 8),
            TextField(
              controller: _notesController,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                hintText: 'Add a little context...',
              ),
            ),
            const SizedBox(height: 20),
            const _FieldLabel(label: 'Priority'),
            const SizedBox(height: 9),
            Row(
              children: TaskPriority.values
                  .map(
                    (priority) => Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(
                          right: priority == TaskPriority.low ? 0 : 8,
                        ),
                        child: _PriorityChoice(
                          priority: priority,
                          selected: _priority == priority,
                          onPressed: () => setState(() => _priority = priority),
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 20),
            const _FieldLabel(label: 'Due date'),
            const SizedBox(height: 9),
            _EditorActionTile(
              icon: Icons.calendar_today_outlined,
              title: _dateLabel(_dueDate),
              subtitle: 'When should this be finished?',
              onTap: _pickDate,
            ),
            const SizedBox(height: 9),
            _EditorActionTile(
              icon: Icons.notifications_none_rounded,
              title: _hasReminder && _reminder != null
                  ? 'Reminder at ${_formatTime(_reminder!)}'
                  : 'Add a reminder',
              subtitle: _hasReminder
                  ? 'You can change this any time.'
                  : 'Get a gentle nudge before it is due.',
              onTap: _pickReminder,
              trailing: _hasReminder
                  ? IconButton(
                      onPressed: () => setState(() {
                        _hasReminder = false;
                        _reminder = null;
                      }),
                      icon: const Icon(Icons.close_rounded, size: 18),
                    )
                  : null,
            ),
            const SizedBox(height: 24),
            _PrimaryButton(
              label: widget.task == null ? 'Add task' : 'Save changes',
              onPressed: _save,
              icon: Icons.check_rounded,
            ),
          ],
        ),
      ),
    );
  }
}

class TaskCard extends StatelessWidget {
  const TaskCard({
    required this.task,
    required this.onToggle,
    required this.onTap,
    this.showDate = false,
    super.key,
  });

  final EvaTask task;
  final VoidCallback onToggle;
  final VoidCallback onTap;
  final bool showDate;

  @override
  Widget build(BuildContext context) {
    final today = _dateOnly(DateTime.now());
    final overdue = task.dueDate.isBefore(today) && !task.completed;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(17),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(17),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 13, 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GestureDetector(
                onTap: onToggle,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: 22,
                  height: 22,
                  margin: const EdgeInsets.only(top: 1, right: 12),
                  decoration: BoxDecoration(
                    color: task.completed
                        ? EvaColors.indigo
                        : Colors.transparent,
                    border: Border.all(
                      color: task.completed
                          ? EvaColors.indigo
                          : EvaColors.subtle,
                      width: 1.5,
                    ),
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: task.completed
                      ? const Icon(
                          Icons.check_rounded,
                          color: Colors.white,
                          size: 16,
                        )
                      : null,
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      task.title,
                      style: TextStyle(
                        color: task.completed
                            ? EvaColors.subtle
                            : EvaColors.ink,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        decoration: task.completed
                            ? TextDecoration.lineThrough
                            : null,
                        decorationColor: EvaColors.subtle,
                      ),
                    ),
                    const SizedBox(height: 9),
                    Row(
                      children: [
                        _PriorityPill(priority: task.priority),
                        const SizedBox(width: 8),
                        Icon(
                          overdue
                              ? Icons.warning_amber_rounded
                              : Icons.schedule_rounded,
                          size: 14,
                          color: overdue ? EvaColors.red : EvaColors.subtle,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            showDate
                                ? _taskDateLabel(task.dueDate)
                                : _timeOrDateLabel(task.dueDate),
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: overdue ? EvaColors.red : EvaColors.muted,
                              fontSize: 11,
                              fontWeight: overdue
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                          ),
                        ),
                        if (task.reminder != null) ...[
                          const SizedBox(width: 8),
                          const Icon(
                            Icons.notifications_active_outlined,
                            size: 14,
                            color: EvaColors.indigo,
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.more_horiz_rounded,
                color: EvaColors.subtle,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        const EvaBrand(),
        Container(
          width: 34,
          height: 34,
          decoration: const BoxDecoration(
            color: EvaColors.lavender,
            shape: BoxShape.circle,
          ),
          child: const Center(
            child: Text(
              'A',
              style: TextStyle(
                color: EvaColors.indigoDark,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class EvaBrand extends StatelessWidget {
  const EvaBrand({super.key});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [EvaColors.indigo, Color(0xFF9B7CF8)],
            ),
            borderRadius: BorderRadius.circular(10),
          ),
          child: const Icon(Icons.check_rounded, color: Colors.white, size: 18),
        ),
        const SizedBox(width: 9),
        const Text(
          'eva.',
          style: TextStyle(
            color: EvaColors.ink,
            fontSize: 21,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.8,
          ),
        ),
      ],
    );
  }
}

class _ProgressCard extends StatelessWidget {
  const _ProgressCard({
    required this.progress,
    required this.completed,
    required this.total,
  });

  final double progress;
  final int completed;
  final int total;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(15, 17, 17, 17),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [EvaColors.indigo, Color(0xFF9B7CF8)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: EvaColors.indigo.withValues(alpha: 0.22),
            blurRadius: 18,
            offset: const Offset(0, 9),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Your daily progress',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  '${(progress * 100).round()}%',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 29,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '$completed of $total tasks completed',
                  style: const TextStyle(
                    color: Color(0xFFF2EEFF),
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            width: 61,
            height: 61,
            child: Stack(
              alignment: Alignment.center,
              children: [
                CircularProgressIndicator(
                  value: 1,
                  strokeWidth: 6,
                  color: const Color(0xFFB6A4FA),
                ),
                CircularProgressIndicator(
                  value: progress,
                  strokeWidth: 6,
                  color: Colors.white,
                  strokeCap: StrokeCap.round,
                ),
                Text(
                  '${(progress * 100).round()}%',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _InsightCard extends StatelessWidget {
  const _InsightCard({required this.completed, required this.remaining});

  final int completed;
  final int remaining;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: EvaColors.lavenderLight,
        borderRadius: BorderRadius.circular(15),
      ),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: const BoxDecoration(
              color: EvaColors.lavender,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.auto_awesome_rounded,
              color: EvaColors.indigoDark,
              size: 16,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              remaining == 0
                  ? 'Everything is checked off. Enjoy the breathing room.'
                  : completed == 0
                  ? 'Start small. One completed task creates momentum.'
                  : '$remaining ${remaining == 1 ? 'task' : 'tasks'} left. You are making good progress.',
              style: const TextStyle(
                color: EvaColors.ink,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WelcomeFeature extends StatelessWidget {
  const _WelcomeFeature({
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 19),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 37,
            height: 37,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: EvaColors.border),
            ),
            child: Icon(icon, color: EvaColors.indigo, size: 19),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: EvaColors.ink,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  description,
                  style: const TextStyle(color: EvaColors.muted, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _GlowOrb extends StatelessWidget {
  const _GlowOrb({required this.color, required this.size});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.42),
      shape: BoxShape.circle,
    ),
  );
}

class _PrimaryButton extends StatelessWidget {
  const _PrimaryButton({
    required this.label,
    required this.onPressed,
    required this.icon,
  });

  final String label;
  final VoidCallback onPressed;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 54,
      child: FilledButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, size: 19),
        label: Text(label),
        style: FilledButton.styleFrom(
          backgroundColor: EvaColors.indigo,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15),
          ),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

class _AccessToggle extends StatelessWidget {
  const _AccessToggle({
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onPressed,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: selected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(11),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: EvaColors.indigo.withValues(alpha: 0.07),
                      blurRadius: 8,
                    ),
                  ]
                : null,
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                color: selected ? EvaColors.ink : EvaColors.muted,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Text(
    label,
    style: const TextStyle(
      color: EvaColors.ink,
      fontSize: 12,
      fontWeight: FontWeight.w700,
    ),
  );
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({
    required this.title,
    required this.count,
    required this.color,
  });

  final String title;
  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Text(title, style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(width: 8),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          '$count',
          style: TextStyle(
            color: color,
            fontSize: 10,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    ],
  );
}

class _PriorityPill extends StatelessWidget {
  const _PriorityPill({required this.priority});

  final TaskPriority priority;

  @override
  Widget build(BuildContext context) {
    final color = _priorityColor(priority);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        _priorityLabel(priority),
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _PriorityChoice extends StatelessWidget {
  const _PriorityChoice({
    required this.priority,
    required this.selected,
    required this.onPressed,
  });

  final TaskPriority priority;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final color = _priorityColor(priority);
    return GestureDetector(
      onTap: onPressed,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(
          color: selected ? color.withValues(alpha: 0.1) : Colors.white,
          border: Border.all(
            color: selected ? color : EvaColors.border,
            width: selected ? 1.4 : 1,
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Center(
          child: Text(
            _priorityLabel(priority),
            style: TextStyle(
              color: selected ? color : EvaColors.muted,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => ChoiceChip(
    label: Text(label),
    selected: selected,
    onSelected: (_) => onPressed(),
    selectedColor: EvaColors.lavender,
    backgroundColor: Colors.white,
    side: BorderSide(color: selected ? EvaColors.lavender : EvaColors.border),
    labelStyle: TextStyle(
      color: selected ? EvaColors.indigoDark : EvaColors.muted,
      fontSize: 12,
      fontWeight: FontWeight.w700,
    ),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
  );
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(17),
    ),
    child: Column(
      children: [
        Icon(icon, color: EvaColors.indigo, size: 27),
        const SizedBox(height: 10),
        Text(
          title,
          style: const TextStyle(
            color: EvaColors.ink,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          description,
          textAlign: TextAlign.center,
          style: const TextStyle(color: EvaColors.muted, fontSize: 12),
        ),
      ],
    ),
  );
}

class _SettingsSectionLabel extends StatelessWidget {
  const _SettingsSectionLabel({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Text(
    label,
    style: const TextStyle(
      color: EvaColors.subtle,
      fontSize: 10,
      letterSpacing: 1.1,
      fontWeight: FontWeight.w800,
    ),
  );
}

class _SettingsTile extends StatelessWidget {
  const _SettingsTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.trailing,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 35,
                height: 35,
                decoration: const BoxDecoration(
                  color: EvaColors.lavenderLight,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: EvaColors.indigo, size: 18),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: EvaColors.ink,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: EvaColors.muted,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              trailing,
            ],
          ),
        ),
      ),
    );
  }
}

class _EditorActionTile extends StatelessWidget {
  const _EditorActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(15),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(15),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
          child: Row(
            children: [
              Icon(icon, color: EvaColors.indigo, size: 20),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: EvaColors.ink,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: EvaColors.muted,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              trailing ??
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: EvaColors.subtle,
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

const _eyebrowStyle = TextStyle(
  color: EvaColors.subtle,
  fontSize: 10,
  fontWeight: FontWeight.w700,
  letterSpacing: 0.8,
);
const _calendarLabelStyle = TextStyle(
  color: EvaColors.subtle,
  fontSize: 10,
  fontWeight: FontWeight.w700,
);
const _weekdayLabels = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

BoxDecoration _cardDecoration() =>
    BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(17));

DateTime _dateOnly(DateTime date) => DateTime(date.year, date.month, date.day);

bool _isSameDay(DateTime first, DateTime second) =>
    first.year == second.year &&
    first.month == second.month &&
    first.day == second.day;

String _fullDate(DateTime date) =>
    '${_weekdayNames[date.weekday - 1]}, ${_monthNames[date.month - 1]} ${date.day}';

String _dateLabel(DateTime date) => _isSameDay(date, DateTime.now())
    ? 'Today'
    : '${_weekdayNames[date.weekday - 1]}, ${_monthNames[date.month - 1]} ${date.day}';

String _monthName(DateTime date) =>
    '${_monthNames[date.month - 1]} ${date.year}';

String _taskDateLabel(DateTime date) => _isSameDay(date, DateTime.now())
    ? 'Today · ${_formatTime(date)}'
    : '${_monthNames[date.month - 1].substring(0, 3)} ${date.day} · ${_formatTime(date)}';

String _timeOrDateLabel(DateTime date) => _isSameDay(date, DateTime.now())
    ? _formatTime(date)
    : '${_monthNames[date.month - 1].substring(0, 3)} ${date.day}';

String _formatTime(DateTime date) {
  final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
  final minute = date.minute.toString().padLeft(2, '0');
  return '$hour:$minute ${date.hour >= 12 ? 'PM' : 'AM'}';
}

List<DateTime> _calendarDays(DateTime month) {
  final first = DateTime(month.year, month.month, 1);
  final start = first.subtract(Duration(days: first.weekday - 1));
  return List.generate(
    42,
    (index) => _dateOnly(start.add(Duration(days: index))),
  );
}

Color _priorityColor(TaskPriority priority) => switch (priority) {
  TaskPriority.high => EvaColors.red,
  TaskPriority.medium => EvaColors.amber,
  TaskPriority.low => EvaColors.green,
};

String _priorityLabel(TaskPriority priority) => switch (priority) {
  TaskPriority.high => 'High',
  TaskPriority.medium => 'Medium',
  TaskPriority.low => 'Low',
};

const _weekdayNames = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];
const _monthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];
