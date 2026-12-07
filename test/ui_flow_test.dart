import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tvk_tracker/core/localization/app_localizations.dart';
import 'package:tvk_tracker/core/models/task_model.dart';
import 'package:tvk_tracker/core/models/team_model.dart';
import 'package:tvk_tracker/core/models/user_profile_model.dart';
import 'package:tvk_tracker/core/services/notification_service.dart';
import 'package:tvk_tracker/core/services/supabase_service.dart';
import 'package:tvk_tracker/core/utils/link_validator.dart';
import 'package:tvk_tracker/core/utils/task_share_helper.dart';
import 'package:tvk_tracker/presentation/providers/auth_provider.dart';
import 'package:tvk_tracker/presentation/providers/gamification_provider.dart';
import 'package:tvk_tracker/presentation/providers/task_provider.dart';
import 'package:tvk_tracker/presentation/providers/team_provider.dart';
import 'package:tvk_tracker/presentation/providers/theme_provider.dart';
import 'package:tvk_tracker/presentation/screens/auth/otp_verification_screen.dart';
import 'package:tvk_tracker/presentation/screens/leader/leader_dashboard_screen.dart';
import 'package:tvk_tracker/presentation/screens/leader/task_create_screen.dart';
import 'package:tvk_tracker/presentation/screens/leader/task_review_screen.dart';
import 'package:tvk_tracker/presentation/screens/member/task_submit_screen.dart';

class _FakeAuthProvider extends ChangeNotifier implements AuthProvider {
  @override
  UserProfile? userProfile = UserProfile(
    id: 'leader-1',
    partyId: 'party-tvk',
    partyCode: 'TVK',
    role: 'leader',
    handle: 'leader_arun',
    fullName: 'Arun Leader',
    district: 'Chennai',
    constituency: 'T.Nagar',
    ward: '10',
    partyPosition: 'Leader',
    showPublicProfile: true,
    createdAt: DateTime.utc(2026, 1, 1),
  );

  @override
  bool isLoading = false;

  @override
  String? errorMessage;

  @override
  bool canResendOtp = true;

  @override
  int resendCooldownSeconds = 0;

  @override
  ProfileLoadStatus profileLoadStatus = ProfileLoadStatus.ok;

  @override
  HandleStatus handleStatus = HandleStatus.idle;

  @override
  void clearError({bool notify = true}) {
    errorMessage = null;
    if (notify) notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeTeamProvider extends ChangeNotifier implements TeamProvider {
  @override
  TeamModel? team = TeamModel(
    id: 'team-1',
    partyId: 'party-tvk',
    leaderId: 'leader-1',
    teamName: 'Chennai Team',
    teamCode: 'TVK123',
    createdAt: DateTime.utc(2026, 1, 1),
  );

  @override
  List<TeamMemberModel> members = [
    TeamMemberModel(
      id: 'tm-1',
      teamId: 'team-1',
      memberId: 'member-1',
      status: 'active',
      fullName: 'y',
      handle: 'tvktest',
      partyPosition: 'Field Worker',
      ward: '10',
    ),
  ];

  @override
  List<TeamMemberModel> inactiveMembers = [];

  @override
  List<Map<String, dynamic>> editRequests = [];

  @override
  List<Map<String, dynamic>> incomingRequests = [];

  @override
  List<Map<String, dynamic>> outgoingRequests = [];

  @override
  List<Map<String, dynamic>> groups = [];

  @override
  List<Map<String, dynamic>> connectionHistory = [];

  @override
  List<Map<String, dynamic>> notifications = [];

  @override
  int get unreadNotificationCount => 0;

  @override
  Map<String, dynamic> historyStats = {'total_events': 0, 'accepted_count': 0, 'pending_count': 0};

  @override
  Map<String, dynamic>? memberCurrentTeam;

  @override
  bool isLoading = false;

  @override
  String? errorMessage;

  int ensureCalledCount = 0;

  @override
  Future<String?> ensureAndLoadLeaderTeam() async {
    ensureCalledCount++;
    return team?.id;
  }

  @override
  Future<void> fetchEditRequests() async {}

  @override
  void subscribeRealtime({required bool isLeader, String? teamId}) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeTaskProvider extends ChangeNotifier implements TaskProvider {
  @override
  List<TaskModel> tasks = [];

  @override
  List<TaskModel> templates = [];

  @override
  List<TaskSubmissionModel> currentSubmissions = [];

  @override
  List<Map<String, dynamic>> currentTaskProgress = [];

  @override
  List<TaskAttachmentModel> currentTaskAttachments = [];

  @override
  bool isLoading = false;

  @override
  String? errorMessage;

  String? lastActiveReviewTaskId;
  String? lastUpdatedStatus;
  String? lastUpdatedNotes;
  String? lastUpdatedRefUrl;
  List<String> submittedPlatforms = [];
  TaskModel? createResult;
  bool createCalled = false;

  @override
  void setActiveReviewTaskId(String? taskId) {
    lastActiveReviewTaskId = taskId;
  }

  @override
  Future<void> fetchTasks({required String teamId, required bool isLeader}) async {}

  @override
  Future<void> fetchTemplates(String teamId) async {}

  @override
  Future<void> fetchTaskAttachments(String taskId) async {}

  @override
  Future<void> fetchTaskSubmissions(String taskId) async {}

  @override
  void subscribeRealtime({required bool isLeader, String? teamId}) {}

  @override
  Future<bool> updateMemberTaskProgress({
    required String taskId,
    required String status,
    String? notes,
    String? referenceUrl,
  }) async {
    lastUpdatedStatus = status;
    lastUpdatedNotes = notes;
    lastUpdatedRefUrl = referenceUrl;
    return true;
  }

  @override
  Future<LinkValidationResult> submitTaskPlatform({
    required String taskId,
    required String platform,
    String? postLink,
    bool isWhatsappShared = false,
  }) async {
    submittedPlatforms.add(platform);
    return const LinkValidationResult(
      isValid: true,
    );
  }

  @override
  Future<TaskModel?> createTask({
    required String teamId,
    required String title,
    String? eventName,
    required DateTime deadline,
    required List<String> platforms,
    String? notes,
    String priority = 'medium',
    String? externalLink,
    required List<String> assignedMemberIds,
    List<Map<String, dynamic>> pendingFiles = const [],
    bool saveAsTemplate = false,
    String? templateName,
    List<int> remindersConfig = const [24, 2],
  }) async {
    createCalled = true;
    return createResult;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeGamificationProvider extends ChangeNotifier implements GamificationProvider {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _wrapWithProviders({
  required Widget child,
  _FakeAuthProvider? auth,
  _FakeTeamProvider? team,
  _FakeTaskProvider? task,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<ThemeProvider>(create: (_) => ThemeProvider()),
      ChangeNotifierProvider<AuthProvider>(create: (_) => auth ?? _FakeAuthProvider()),
      ChangeNotifierProvider<TeamProvider>(create: (_) => team ?? _FakeTeamProvider()),
      ChangeNotifierProvider<TaskProvider>(create: (_) => task ?? _FakeTaskProvider()),
      ChangeNotifierProvider<GamificationProvider>(create: (_) => _FakeGamificationProvider()),
    ],
    child: MaterialApp(
      locale: const Locale('ta'),
      supportedLocales: const [Locale('ta'), Locale('en')],
      localizationsDelegates: const [
        AppLocalizationsDelegate(),
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: child,
    ),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('UI & Resilience Automated Tests', () {
    test('SupabaseService.withRetry recovers from transient Connection reset by peer', () async {
      int attempts = 0;
      final result = await SupabaseService.withRetry(() async {
        attempts++;
        if (attempts < 2) {
          throw Exception('ClientException: Connection reset by peer');
        }
        return 'ok';
      });
      expect(result, equals('ok'));
      expect(attempts, equals(2));
    });

    test('TaskShareHelper builds clickable HTTPS link with task name slug & extracts token', () {
      final link = TaskShareHelper.buildDeepLink(
        'uuid-1',
        shareToken: 'tok_abc123',
        title: 'Evening Campaign',
        taskNumber: 12,
      );
      expect(link, equals('https://partytask.tn/task/evening-campaign?t=tok_abc123'));
      expect(NotificationService.extractTaskIdFromDeepLink(link), equals('tok_abc123'));
      expect(
        NotificationService.extractTaskIdFromDeepLink('tvktracker://task/tok_legacy'),
        equals('tok_legacy'),
      );
    });

    testWidgets('TaskCreateScreen hides media/YouTube UI, avoids redundant team RPC, and creates task cleanly', (tester) async {
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final teamProv = _FakeTeamProvider();
      final taskProv = _FakeTaskProvider()
        ..createResult = TaskModel(
          id: 'task-99',
          teamId: 'team-1',
          taskNumber: 12,
          title: 'Evening Campaign',
          deadline: DateTime.now().add(const Duration(days: 1)),
          platforms: const ['whatsapp'],
          shareToken: 'tok_99',
          createdAt: DateTime.now(),
        );

      await tester.pumpWidget(
        _wrapWithProviders(
          child: const TaskCreateScreen(),
          team: teamProv,
          task: taskProv,
        ),
      );
      await tester.pumpAndSettle();

      // Media upload & YouTube must NOT be present per audit
      expect(find.text('படம் சேர் (Image)'), findsNothing);
      expect(find.text('வீடியோ சேர் (Video)'), findsNothing);
      expect(find.text('YouTube'), findsNothing);
      // Team member @tvktest must be visible and auto-selected without re-calling ensureAndLoadLeaderTeam
      expect(find.textContaining('@tvktest'), findsOneWidget);
      expect(teamProv.ensureCalledCount, equals(0));

      await tester.enterText(find.byType(TextFormField).first, 'Evening Campaign');
      final createBtn = find.byType(ElevatedButton).last;
      await tester.ensureVisible(createBtn);
      await tester.tap(createBtn);
      await tester.pumpAndSettle();

      expect(taskProv.createCalled, isTrue);
      expect(teamProv.ensureCalledCount, equals(0));
      expect(find.text('பணி #12 உருவாக்கப்பட்டது!'), findsOneWidget);
    });

    testWidgets('TaskSubmitScreen renders Not Started/In Progress/Completed, Update Message, Reference URL and saves', (tester) async {
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final taskProv = _FakeTaskProvider();
      final task = TaskModel(
        id: 'task-1',
        teamId: 'team-1',
        taskNumber: 5,
        title: 'Share Update',
        deadline: DateTime.now().add(const Duration(hours: 12)),
        platforms: const [],
        assignmentStatus: 'pending',
        createdAt: DateTime.now(),
      );

      await tester.pumpWidget(
        _wrapWithProviders(
          child: TaskSubmitScreen(task: task),
          task: taskProv,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Not Started'), findsOneWidget);
      expect(find.text('In Progress'), findsOneWidget);
      expect(find.text('Completed'), findsOneWidget);
      expect(find.text('படம் (Opt)'), findsNothing);
      expect(find.text('வீடியோ (Opt)'), findsNothing);

      await tester.enterText(find.byType(TextFormField).at(0), 'Posted to group');
      await tester.enterText(find.byType(TextFormField).at(1), 'https://example.com/post');
      final completeBtn = find.text('முடிக்கப்பட்டது (Completed)');
      await tester.ensureVisible(completeBtn);
      await tester.tap(completeBtn);
      await tester.pumpAndSettle();

      expect(taskProv.lastUpdatedStatus, equals('completed'));
      expect(taskProv.lastUpdatedNotes, equals('Posted to group'));
      expect(taskProv.lastUpdatedRefUrl, equals('https://example.com/post'));
    });

    testWidgets('TaskSubmitScreen enforces mandatory Instagram lock and allows adding extra optional Facebook', (tester) async {
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final taskProv = _FakeTaskProvider();
      final task = TaskModel(
        id: 'task-mandatory-1',
        teamId: 'team-1',
        taskNumber: 7,
        title: 'Insta Mandatory Campaign',
        deadline: DateTime.now().add(const Duration(hours: 12)),
        platforms: const ['instagram'],
        assignmentStatus: 'pending',
        createdAt: DateTime.now(),
      );

      await tester.pumpWidget(
        _wrapWithProviders(
          child: TaskSubmitScreen(task: task),
          task: taskProv,
        ),
      );
      await tester.pumpAndSettle();

      // Mandatory badge must be shown on Instagram, and + FACEBOOK extra chip available
      expect(find.textContaining('கட்டாயம் (Required)'), findsOneWidget);
      expect(find.text('+ FACEBOOK'), findsOneWidget);

      // Tapping Completed without Instagram link must block completion
      final completeBtn = find.text('முடிக்கப்பட்டது (Completed)');
      await tester.ensureVisible(completeBtn);
      await tester.tap(completeBtn);
      await tester.pumpAndSettle();
      expect(taskProv.lastUpdatedStatus, isNull);

      // Add optional Facebook dynamically
      final addFbChip = find.text('+ FACEBOOK');
      await tester.ensureVisible(addFbChip);
      await tester.tap(addFbChip);
      await tester.pumpAndSettle();
      expect(find.text('FACEBOOK'), findsOneWidget);
      expect(find.text('கூடுதல் (Optional)'), findsOneWidget);

      // Enter Instagram link (3rd TextFormField: 0=notes, 1=refUrl, 2=instagram)
      await tester.enterText(find.byType(TextFormField).at(2), 'https://www.instagram.com/p/C12345/');
      await tester.ensureVisible(completeBtn);
      await tester.tap(completeBtn);
      await tester.pumpAndSettle();

      expect(taskProv.submittedPlatforms, contains('instagram'));
      expect(taskProv.lastUpdatedStatus, equals('completed'));
    });

    testWidgets('LeaderDashboardScreen filters All, Pending, Overdue and Completed tasks accurately', (tester) async {
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final now = DateTime.now();
      final taskProv = _FakeTaskProvider()
        ..tasks = [
          TaskModel(
            id: 't-pending',
            teamId: 'team-1',
            taskNumber: 1,
            title: 'Pending Task',
            deadline: now.add(const Duration(days: 1)),
            platforms: const ['whatsapp'],
            assignedCount: 2,
            doneCount: 0,
            pendingCount: 2,
            createdAt: now,
          ),
          TaskModel(
            id: 't-overdue',
            teamId: 'team-1',
            taskNumber: 2,
            title: 'Overdue Task',
            deadline: now.subtract(const Duration(hours: 2)),
            platforms: const ['whatsapp'],
            assignedCount: 2,
            doneCount: 1,
            pendingCount: 1,
            createdAt: now,
          ),
          TaskModel(
            id: 't-done',
            teamId: 'team-1',
            taskNumber: 3,
            title: 'Done Task',
            deadline: now.add(const Duration(days: 1)),
            platforms: const ['whatsapp'],
            assignedCount: 1,
            doneCount: 1,
            pendingCount: 0,
            createdAt: now,
          ),
        ];

      await tester.pumpWidget(
        _wrapWithProviders(
          child: const LeaderDashboardScreen(),
          task: taskProv,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('All (3)'), findsOneWidget);
      expect(find.text('Pending (1)'), findsOneWidget);
      expect(find.text('Overdue (1)'), findsOneWidget);
      expect(find.text('Completed (1)'), findsOneWidget);

      await tester.ensureVisible(find.text('Overdue (1)'));
      await tester.tap(find.text('Overdue (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Overdue Task'), findsOneWidget);
      expect(find.text('Pending Task'), findsNothing);

      await tester.ensureVisible(find.text('Completed (1)'));
      await tester.tap(find.text('Completed (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Done Task'), findsOneWidget);
      expect(find.text('Overdue Task'), findsNothing);
    });

    testWidgets('TaskReviewScreen displays member status, message, reference URL & completion date', (tester) async {
      final taskProv = _FakeTaskProvider()
        ..currentTaskProgress = [
          {
            'assignment_id': 'a-1',
            'member_id': 'member-1',
            'member_name': 'Kumar',
            'member_handle': 'kumar01',
            'status': 'completed',
            'requires_reassignment': false,
            'progress_notes': 'Shared cleanly',
            'reference_url': 'https://example.com/proof',
            'completed_at': '2026-12-07T10:30:00Z',
            'updated_at': '2026-12-07T10:30:00Z',
          }
        ];

      await tester.pumpWidget(
        _wrapWithProviders(
          child: const TaskReviewScreen(taskId: 't-1', taskTitle: 'Test Task'),
          task: taskProv,
        ),
      );
      await tester.pumpAndSettle();

      expect(taskProv.lastActiveReviewTaskId, equals('t-1'));
      expect(find.textContaining('@kumar01'), findsOneWidget);
      expect(find.textContaining('Completed'), findsOneWidget);
      expect(find.textContaining('Shared cleanly'), findsOneWidget);
      expect(find.textContaining('https://example.com/proof'), findsOneWidget);
      expect(find.textContaining('முடிக்கப்பட்ட தேதி:'), findsOneWidget);
    });

    testWidgets('OtpVerificationScreen toggles 6 and 8 digits cleanly without disposal errors', (tester) async {
      await tester.pumpWidget(
        _wrapWithProviders(
          child: const OtpVerificationScreen(
            email: 'test@example.com',
            isSignUp: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(TextField), findsNWidgets(6));
      await tester.tap(find.text('8 இலக்கங்கள் (8 Digits)'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNWidgets(8));
      expect(find.text('மின்னஞ்சலை மாற்று (Edit Email)'), findsOneWidget);
    });
  });
}
