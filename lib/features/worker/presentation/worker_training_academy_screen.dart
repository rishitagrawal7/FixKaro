import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/worker_repository.dart';

class WorkerTrainingAcademyScreen extends StatefulWidget {
  const WorkerTrainingAcademyScreen({super.key});

  @override
  State<WorkerTrainingAcademyScreen> createState() => _WorkerTrainingAcademyScreenState();
}

class _WorkerTrainingAcademyScreenState extends State<WorkerTrainingAcademyScreen> {
  final WorkerRepository _repository = WorkerRepository.instance;
  bool _isLoading = true;
  List<Map<String, dynamic>> _courses = [];

  @override
  void initState() {
    super.initState();
    _loadCourses();
  }

  Future<void> _loadCourses() async {
    setState(() => _isLoading = true);
    try {
      final list = await _repository.fetchAcademyCourses();
      if (mounted) {
        setState(() {
          _courses = list;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final completedCount = _courses.where((c) => c['isCompleted'] == true).length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('FixKaro Training Academy'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loadCourses,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadCourses,
              color: FixKaroDesignSystem.successGreen,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 800),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Hero Progress Card
                        Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF312E81), Color(0xFF4338CA)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusLg),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: FixKaroDesignSystem.warningAmber,
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: const Text('SKILL ACADEMY', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.black)),
                                  ),
                                  const Spacer(),
                                  const Icon(Icons.school_rounded, color: Colors.white, size: 24),
                                ],
                              ),
                              const SizedBox(height: 14),
                              Text(
                                '$completedCount / ${_courses.length} Certified Courses',
                                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white),
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                'Pass module quizzes to earn verified professional badges, lower platform commissions, and advance your partner career rank.',
                                style: TextStyle(color: Colors.white70, fontSize: 13),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 20),

                        Text(
                          'Available Certification Modules',
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 12),

                        if (_courses.isEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 40),
                            child: FixKaroEmptyState(
                              title: 'No academy courses loaded',
                              description: 'New certified courses will appear here shortly.',
                            ),
                          )
                        else
                          ..._courses.map((course) => _buildCourseCard(context, course)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
    );
  }

  Widget _buildCourseCard(BuildContext context, Map<String, dynamic> course) {
    final courseId = course['id'] as String? ?? '';
    final title = course['title'] as String? ?? 'Certification Course';
    final category = course['category'] as String? ?? 'General';
    final duration = course['durationMinutes'] as num? ?? 20;
    final totalLessons = course['totalLessons'] as num? ?? 4;
    final badge = course['rewardBadge'] as String? ?? 'Skill Specialist';
    final isCompleted = course['isCompleted'] as bool? ?? false;
    final progress = (course['progressPercent'] as num? ?? 0) / 100.0;
    final certId = course['certificateId'] as String?;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: FixKaroDesignSystem.cardSurface,
        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
        border: Border.all(
          color: isCompleted ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.cardBorder,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: isCompleted
                        ? FixKaroDesignSystem.successGreen.withValues(alpha: 0.15)
                        : const Color(0xFF2563EB).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    isCompleted ? 'CERTIFIED' : 'IN PROGRESS',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: isCompleted ? FixKaroDesignSystem.successGreen : const Color(0xFF2563EB),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text('$category • $duration mins • $totalLessons lessons', style: const TextStyle(fontSize: 12, color: FixKaroTheme.mutedText)),
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(Icons.military_tech_rounded, size: 16, color: FixKaroDesignSystem.warningAmber),
                const SizedBox(width: 6),
                Text('Badge: $badge', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
              ],
            ),
            if (certId != null) ...[
              const SizedBox(height: 4),
              Text('Certificate ID: $certId', style: const TextStyle(fontSize: 11, color: FixKaroDesignSystem.successGreen, fontWeight: FontWeight.bold)),
            ],
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 6,
                backgroundColor: FixKaroDesignSystem.cardBorder,
                color: isCompleted ? FixKaroDesignSystem.successGreen : const Color(0xFF2563EB),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                ElevatedButton(
                  onPressed: () => _openCourseQuiz(context, courseId, title),
                  child: Text(isCompleted ? 'Review & Retake Quiz' : 'Start Lesson & Quiz'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _openCourseQuiz(BuildContext context, String courseId, String title) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _CourseQuizModal(
        courseId: courseId,
        courseTitle: title,
        onQuizCompleted: () {
          _loadCourses();
        },
      ),
    );
  }
}

class _CourseQuizModal extends StatefulWidget {
  final String courseId;
  final String courseTitle;
  final VoidCallback onQuizCompleted;

  const _CourseQuizModal({
    required this.courseId,
    required this.courseTitle,
    required this.onQuizCompleted,
  });

  @override
  State<_CourseQuizModal> createState() => _CourseQuizModalState();
}

class _CourseQuizModalState extends State<_CourseQuizModal> {
  final WorkerRepository _repository = WorkerRepository.instance;
  bool _isLoading = true;
  List<Map<String, dynamic>> _questions = [];
  final Map<int, int> _selectedAnswers = {};
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _loadQuiz();
  }

  Future<void> _loadQuiz() async {
    final details = await _repository.fetchAcademyCourseDetails(widget.courseId);
    if (mounted) {
      final qList = (details?['quizQuestions'] as List<dynamic>?)?.cast<Map<String, dynamic>>() ?? [];
      setState(() {
        if (qList.isNotEmpty) {
          _questions = qList;
        } else {
          // Fallback questions
          _questions = [
            {
              'question': 'What is mandatory to wear before entering customer premises?',
              'options': ['Clean FixKaro uniform and shoe covers', 'Casual clothes', 'Nothing specific']
            },
            {
              'question': 'When must extra part replacement costs be confirmed with the customer?',
              'options': ['After complete installation', 'Prior to unboxing or installing parts', 'Never confirm']
            },
            {
              'question': 'How do you verify completed service with the client?',
              'options': ['Leave without checking', 'Demonstrate operating appliance and verify on app', 'Ask them to test tomorrow']
            }
          ];
        }
        _isLoading = false;
      });
    }
  }

  Future<void> _submitQuiz() async {
    setState(() => _isSubmitting = true);
    final answers = List.generate(_questions.length, (i) => _selectedAnswers[i] ?? 0);
    final res = await _repository.submitAcademyQuiz(widget.courseId, answers);

    if (mounted) {
      setState(() => _isSubmitting = false);
      Navigator.pop(context);
      final msg = res['message'] as String? ?? 'Quiz submitted!';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(msg),
          backgroundColor: FixKaroDesignSystem.successGreen,
        ),
      );
      widget.onQuizCompleted();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.only(
        top: 20,
        left: 20,
        right: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      decoration: const BoxDecoration(
        color: FixKaroDesignSystem.cardSurface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: _isLoading
          ? const SizedBox(height: 200, child: Center(child: CircularProgressIndicator()))
          : SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          widget.courseTitle,
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                      ),
                      IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
                    ],
                  ),
                  const Text('Answer all questions correctly (passing score: 70%+):', style: TextStyle(fontSize: 12, color: FixKaroTheme.mutedText)),
                  const SizedBox(height: 16),
                  ..._questions.asMap().entries.map((entry) {
                    final qIndex = entry.key;
                    final qData = entry.value;
                    final qText = qData['question'] as String? ?? '';
                    final options = (qData['options'] as List<dynamic>?)?.cast<String>() ?? [];

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Q${qIndex + 1}: $qText', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                          const SizedBox(height: 6),
                          ...options.asMap().entries.map((optEntry) {
                            final optIndex = optEntry.key;
                            final optText = optEntry.value;
                            return RadioListTile<int>(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              title: Text(optText, style: const TextStyle(fontSize: 12)),
                              value: optIndex,
                              groupValue: _selectedAnswers[qIndex],
                              onChanged: (v) => setState(() => _selectedAnswers[qIndex] = v!),
                            );
                          }),
                        ],
                      ),
                    );
                  }),
                  const SizedBox(height: 10),
                  ElevatedButton(
                    onPressed: _isSubmitting ? null : _submitQuiz,
                    child: _isSubmitting
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Text('Submit Quiz & Issue Certificate'),
                  ),
                ],
              ),
            ),
    );
  }
}
