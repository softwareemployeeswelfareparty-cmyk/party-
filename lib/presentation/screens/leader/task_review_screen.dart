import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/services/storage_service.dart';
import '../../../core/utils/task_share_helper.dart';
import '../../providers/task_provider.dart';
import '../../providers/team_provider.dart';
import '../../providers/theme_provider.dart';
import '../../widgets/party_glass_card.dart';

class TaskReviewScreen extends StatefulWidget {
  final String taskId;
  final String taskTitle;
  final String? shareToken;

  const TaskReviewScreen({
    super.key,
    required this.taskId,
    required this.taskTitle,
    this.shareToken,
  });

  @override
  State<TaskReviewScreen> createState() => _TaskReviewScreenState();
}

class _TaskReviewScreenState extends State<TaskReviewScreen> {
  final Set<String> _selectedSubmissionIds = {};
  TaskProvider? _taskProviderRef;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _taskProviderRef = Provider.of<TaskProvider>(context, listen: false);
      _taskProviderRef!.setActiveReviewTaskId(widget.taskId);
      _taskProviderRef!.fetchTaskSubmissions(widget.taskId);
    });
  }

  @override
  void dispose() {
    _taskProviderRef?.setActiveReviewTaskId(null);
    super.dispose();
  }

  String _formatDateTime(dynamic raw) {
    if (raw == null) return '';
    final dt = DateTime.tryParse(raw.toString())?.toLocal();
    if (dt == null) return '';
    return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year} '
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  String _statusLabel(String raw) {
    switch (raw) {
      case 'pending':
        return 'Not Started';
      case 'in_progress':
        return 'In Progress';
      case 'submitted':
      case 'completed':
        return 'Completed';
      case 'reassignment_required':
        return 'Reassignment Required';
      default:
        return raw.toUpperCase();
    }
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

  void _openAttachment(String filePath) async {
    final signed = await StorageService.instance.getSignedUrl(filePath);
    if (signed == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('கோப்பைத் திறக்க முடியவில்லை.')),
        );
      }
      return;
    }
    _openLink(signed);
  }

  void _showReassignDialog(String assignmentId) {
    final teamProv = Provider.of<TeamProvider>(context, listen: false);
    final activeMembers = teamProv.members;
    if (activeMembers.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('மாற்றம் செய்ய செயலில் உள்ள உறுப்பினர்கள் இல்லை.')),
      );
      return;
    }
    String selectedMemberId = activeMembers.first.memberId;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('பணியை வேறு உறுப்பினருக்கு ஒதுக்கு'),
          content: DropdownButtonFormField<String>(
            value: selectedMemberId,
            isExpanded: true,
            items: activeMembers.map((m) {
              return DropdownMenuItem(
                value: m.memberId,
                child: Text('${m.fullName} (@${m.handle})'),
              );
            }).toList(),
            onChanged: (v) {
              if (v != null) setDialogState(() => selectedMemberId = v);
            },
            decoration: const InputDecoration(
              labelText: 'புதிய உறுப்பினர்',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('ரத்து'),
            ),
            ElevatedButton(
              onPressed: () async {
                final taskProv = Provider.of<TaskProvider>(context, listen: false);
                Navigator.of(ctx).pop();
                final ok = await taskProv.reassignTaskAssignment(
                  taskId: widget.taskId,
                  assignmentId: assignmentId,
                  newMemberId: selectedMemberId,
                );
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(ok
                          ? 'பணி வெற்றிகரமாக மாற்றப்பட்டது.'
                          : (taskProv.errorMessage ?? 'பணி மாற்ற முடியவில்லை.')),
                    ),
                  );
                }
              },
              child: const Text('ஒதுக்கு'),
            ),
          ],
        ),
      ),
    );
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
              final deepLink = TaskShareHelper.buildDeepLink(
                widget.taskId,
                shareToken: widget.shareToken,
                title: widget.taskTitle,
              );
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
            : RefreshIndicator(
                onRefresh: () => taskProv.fetchTaskSubmissions(widget.taskId),
                child: ListView(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  children: [
                    // Assigned Members Progress & Deleted Member Reassignment (Phase 6 & 10C)
                    if (taskProv.currentTaskProgress.isNotEmpty)
                      PartyGlassCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'உறுப்பினர் பணி நிலை (Member Progress)',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                            ),
                            const SizedBox(height: 8),
                            ...taskProv.currentTaskProgress.map((p) {
                              final needsReassign = p['requires_reassignment'] == true;
                              final status = p['status']?.toString() ?? 'pending';
                              final name = p['member_name']?.toString() ?? 'Removed Member';
                              final handle = p['member_handle']?.toString();
                              final notes = p['progress_notes']?.toString();
                              final refUrl = p['reference_url']?.toString();
                              final completedStr = _formatDateTime(p['completed_at']);
                              final updatedStr = _formatDateTime(p['updated_at']);
                              final isDone = status == 'completed' || status == 'submitted';
                              return Container(
                                margin: const EdgeInsets.only(bottom: 8),
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: needsReassign
                                      ? Colors.red.shade50
                                      : isDone
                                          ? Colors.green.shade50
                                          : Colors.grey.shade50,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: needsReassign
                                        ? Colors.red.shade200
                                        : isDone
                                            ? Colors.green.shade200
                                            : Colors.grey.shade200,
                                  ),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            needsReassign
                                                ? 'முன்னாள் உறுப்பினர் • Reassignment Required'
                                                : '$name ${handle != null ? '(@$handle)' : ''}',
                                            style: TextStyle(
                                              fontWeight: FontWeight.w600,
                                              fontSize: 13,
                                              color: needsReassign ? Colors.red.shade800 : Colors.black87,
                                            ),
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            'நிலை: ${_statusLabel(status)}',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.bold,
                                              color: isDone ? Colors.green.shade800 : Colors.indigo.shade700,
                                            ),
                                          ),
                                          if (notes != null && notes.isNotEmpty) ...[
                                            const SizedBox(height: 3),
                                            Text(
                                              'செய்தி: $notes',
                                              style: TextStyle(fontSize: 12, color: Colors.grey.shade800),
                                            ),
                                          ],
                                          if (refUrl != null && refUrl.isNotEmpty) ...[
                                            const SizedBox(height: 3),
                                            InkWell(
                                              onTap: () => _openLink(refUrl),
                                              child: Text(
                                                'லிங்க்: $refUrl',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                  color: Colors.blue,
                                                  decoration: TextDecoration.underline,
                                                ),
                                              ),
                                            ),
                                          ],
                                          if (completedStr.isNotEmpty)
                                            Padding(
                                              padding: const EdgeInsets.only(top: 3),
                                              child: Text(
                                                'முடிக்கப்பட்ட தேதி: $completedStr',
                                                style: TextStyle(fontSize: 11, color: Colors.green.shade900),
                                              ),
                                            )
                                          else if (updatedStr.isNotEmpty)
                                            Padding(
                                              padding: const EdgeInsets.only(top: 3),
                                              child: Text(
                                                'புதுப்பிப்பு: $updatedStr',
                                                style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    if (!needsReassign)
                                      IconButton(
                                        icon: const Icon(Icons.share_rounded, color: Colors.green, size: 20),
                                        tooltip: 'WhatsApp-ல் அனுப்பு',
                                        onPressed: () {
                                          final deepLink = TaskShareHelper.buildDeepLink(
                                            widget.taskId,
                                            shareToken: widget.shareToken,
                                            title: widget.taskTitle,
                                          );
                                          final msg = '📢 *களப்பணி (${name}):* ${widget.taskTitle}\n🔗 $deepLink';
                                          TaskShareHelper.openWhatsAppShare(context, msg);
                                        },
                                      ),
                                    if (needsReassign && p['assignment_id'] != null)
                                      ElevatedButton(
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: Colors.red.shade700,
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                        ),
                                        onPressed: () => _showReassignDialog(p['assignment_id'].toString()),
                                        child: const Text('மாற்று', style: TextStyle(fontSize: 12, color: Colors.white)),
                                      ),
                                  ],
                                ),
                              );
                            }),
                          ],
                        ),
                      ),

                    // Private Storage Attachments Viewer (Phase 7)
                    if (taskProv.currentTaskAttachments.isNotEmpty)
                      PartyGlassCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'இணைக்கப்பட்ட கோப்புகள் (Media Attachments)',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: taskProv.currentTaskAttachments.map((att) {
                                final isVid = att.mediaType == 'video';
                                return OutlinedButton.icon(
                                  onPressed: () => _openAttachment(att.filePath),
                                  icon: Icon(isVid ? Icons.videocam_rounded : Icons.image_rounded, size: 18),
                                  label: Text(att.fileName.isNotEmpty ? att.fileName : (isVid ? 'Video' : 'Image')),
                                );
                              }).toList(),
                            ),
                          ],
                        ),
                      ),

                    if (taskProv.currentSubmissions.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(36.0),
                        child: Center(
                          child: Column(
                            children: [
                              Icon(Icons.inbox_outlined, size: 56, color: Colors.grey.shade400),
                              const SizedBox(height: 12),
                              const Text('இன்னும் சமர்ப்பிப்புகள் வரவில்லை'),
                            ],
                          ),
                        ),
                      )
                    else
                      ...taskProv.currentSubmissions.map((sub) {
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
                                          '@${sub.memberHandle ?? 'member'} • ${sub.platform.toUpperCase()}',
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
                      }),
                  ],
                ),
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
