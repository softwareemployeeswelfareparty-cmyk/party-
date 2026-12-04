import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/utils/task_share_helper.dart';
import '../../providers/task_provider.dart';
import '../../providers/theme_provider.dart';
import '../../widgets/party_glass_card.dart';

class TaskReviewScreen extends StatefulWidget {
  final String taskId;
  final String taskTitle;

  const TaskReviewScreen({
    super.key,
    required this.taskId,
    required this.taskTitle,
  });

  @override
  State<TaskReviewScreen> createState() => _TaskReviewScreenState();
}

class _TaskReviewScreenState extends State<TaskReviewScreen> {
  final Set<String> _selectedSubmissionIds = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Provider.of<TaskProvider>(context, listen: false).fetchTaskSubmissions(widget.taskId);
    });
  }

  void _openLink(String? url) async {
    if (url == null || url.isEmpty) return;
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  void _bulkApprove() async {
    if (_selectedSubmissionIds.isEmpty) return;
    final taskProv = Provider.of<TaskProvider>(context, listen: false);
    final count = await taskProv.bulkApproveSubmissions(_selectedSubmissionIds.toList());
    
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$count சமர்ப்பிப்புகள் மொத்தமாக அங்கீகரிக்கப்பட்டன!')),
      );
      setState(() {
        _selectedSubmissionIds.clear();
      });
      taskProv.fetchTaskSubmissions(widget.taskId);
    }
  }

  void _showRejectDialog(String submissionId) {
    final reasonController = TextEditingController();
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('நிராகரிப்புக்கான காரணம்'),
          content: TextField(
            controller: reasonController,
            maxLines: 2,
            decoration: const InputDecoration(
              hintText: 'எ.கா: தவறான பதிவு இணைப்பு, கட்சியின் நிலைப்பாடு இல்லாத உள்ளடக்கம்',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('ரத்து'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              onPressed: () {
                final reason = reasonController.text.trim();
                if (reason.isEmpty) return;
                Provider.of<TaskProvider>(context, listen: false).rejectSubmission(submissionId, reason);
                Navigator.of(context).pop();
              },
              child: const Text('நிராகரி'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final taskProv = Provider.of<TaskProvider>(context);
    final themeProvider = Provider.of<ThemeProvider>(context);
    final partyTheme = themeProvider.currentPartyTheme;

    final pendingSubmissions = taskProv.currentSubmissions.where((s) => s.status == 'pending').toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.taskTitle),
        actions: [
          IconButton(
            icon: const Icon(Icons.share_rounded),
            tooltip: 'WhatsApp-ல் பகிர் (Share)',
            onPressed: () {
              final deepLink = TaskShareHelper.buildDeepLink(widget.taskId);
              final msg = '📢 *களப்பணி:* ${widget.taskTitle}\n🔗 $deepLink';
              TaskShareHelper.openWhatsAppShare(context, msg);
            },
          ),
        ],
      ),
      bottomNavigationBar: pendingSubmissions.isNotEmpty && _selectedSubmissionIds.isNotEmpty
          ? Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 10)],
              ),
              child: ElevatedButton.icon(
                onPressed: _bulkApprove,
                icon: const Icon(Icons.done_all_rounded),
                label: Text('${loc.text('bulk_approve')} (${_selectedSubmissionIds.length})'),
                style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
              ),
            )
          : null,
      body: SafeArea(
        child: taskProv.isLoading
            ? const Center(child: CircularProgressIndicator())
            : taskProv.currentSubmissions.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.inbox_outlined, size: 56, color: Colors.grey.shade400),
                        const SizedBox(height: 12),
                        const Text('இன்னும் சமர்ப்பிப்புகள் வரவில்லை'),
                      ],
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    itemCount: taskProv.currentSubmissions.length,
                    itemBuilder: (context, index) {
                      final sub = taskProv.currentSubmissions[index];
                      final isSelected = _selectedSubmissionIds.contains(sub.id);

                      return PartyGlassCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                if (sub.status == 'pending')
                                  Checkbox(
                                    value: isSelected,
                                    onChanged: (val) {
                                      setState(() {
                                        if (val == true) {
                                          _selectedSubmissionIds.add(sub.id);
                                        } else {
                                          _selectedSubmissionIds.remove(sub.id);
                                        }
                                      });
                                    },
                                  ),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        sub.memberName ?? 'கள உறுப்பினர்',
                                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                                      ),
                                      Text(
                                        '@${sub.memberHandle ?? 'member'} &bull; ${sub.platform.toUpperCase()}',
                                        style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                                      ),
                                    ],
                                  ),
                                ),
                                _buildStatusBadge(sub.status),
                              ],
                            ),
                            const Divider(height: 16),

                            // Post Link Preview or WhatsApp status
                            if (sub.platform == 'whatsapp') ...[
                              Row(
                                children: [
                                  const Icon(Icons.check_circle, color: Colors.green, size: 20),
                                  const SizedBox(width: 8),
                                  Text(loc.text('whatsapp_shared_tick'), style: const TextStyle(fontWeight: FontWeight.w600)),
                                ],
                              ),
                            ] else if (sub.postLink != null) ...[
                              InkWell(
                                onTap: () => _openLink(sub.postLink),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                  decoration: BoxDecoration(
                                    color: Colors.blue.shade50,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(Icons.link_rounded, color: Colors.blue, size: 18),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          sub.postLink!,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(color: Colors.blue, fontWeight: FontWeight.bold, fontSize: 13),
                                        ),
                                      ),
                                      const Icon(Icons.open_in_new_rounded, size: 16, color: Colors.blue),
                                    ],
                                  ),
                                ),
                              ),
                            ],

                            if (sub.status == 'rejected' && sub.rejectionReason != null) ...[
                              const SizedBox(height: 8),
                              Text(
                                'நிராகரிப்பு காரணம்: ${sub.rejectionReason}',
                                style: const TextStyle(color: Colors.red, fontSize: 12, fontWeight: FontWeight.bold),
                              ),
                            ],

                            // Actions for pending submissions
                            if (sub.status == 'pending') ...[
                              const SizedBox(height: 12),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  TextButton.icon(
                                    onPressed: () => _showRejectDialog(sub.id),
                                    icon: const Icon(Icons.close, color: Colors.red),
                                    label: Text(loc.text('reject'), style: const TextStyle(color: Colors.red)),
                                  ),
                                  const SizedBox(width: 8),
                                  ElevatedButton.icon(
                                    onPressed: () => taskProv.approveSubmission(sub.id),
                                    icon: const Icon(Icons.check),
                                    label: const Text('ஒப்புதல் அளி'),
                                    style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
      ),
    );
  }

  Widget _buildStatusBadge(String status) {
    Color bg;
    Color text;
    String label;

    switch (status) {
      case 'approved':
        bg = Colors.green.shade100;
        text = Colors.green.shade900;
        label = 'ஒப்புதல்';
        break;
      case 'rejected':
        bg = Colors.red.shade100;
        text = Colors.red.shade900;
        label = 'நிராகரிக்கப்பட்டது';
        break;
      case 'pending_reapproval':
        bg = Colors.amber.shade100;
        text = Colors.amber.shade900;
        label = 'மீள்-ஒப்புதல்';
        break;
      default:
        bg = Colors.orange.shade100;
        text = Colors.orange.shade900;
        label = 'நிலுவை';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
      child: Text(label, style: TextStyle(color: text, fontWeight: FontWeight.bold, fontSize: 11)),
    );
  }
}
