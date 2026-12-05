import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../providers/task_provider.dart';
import '../providers/team_provider.dart';
import '../screens/auth/signin_screen.dart';

class AccountSettingsActions {
  /// Opens the Rename Handle dialog with live availability check (Phase 1)
  static Future<void> showRenameHandleDialog(BuildContext context) async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final currentHandle = auth.userProfile?.handle ?? '';
    final controller = TextEditingController(text: currentHandle);

    await showDialog(
      context: context,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            final authListen = Provider.of<AuthProvider>(ctx);
            return AlertDialog(
              title: const Text('ஹேண்டில் மாற்றுக (Rename Handle)'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'உங்கள் கணக்கு ID மாறாது; புதிய ஹேண்டில் அனைத்து இடங்களிலும் புதுப்பிக்கப்படும்.',
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: controller,
                    decoration: InputDecoration(
                      prefixText: '@',
                      hintText: 'new_handle',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      suffixIcon: authListen.handleStatus == HandleStatus.checking
                          ? const Padding(
                              padding: EdgeInsets.all(12),
                              child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                            )
                          : authListen.handleStatus == HandleStatus.available
                              ? const Icon(Icons.check_circle, color: Colors.green)
                              : authListen.handleStatus == HandleStatus.taken ||
                                      authListen.handleStatus == HandleStatus.invalid
                                  ? const Icon(Icons.cancel, color: Colors.red)
                                  : null,
                    ),
                    onChanged: (v) => auth.checkHandleLive(v),
                  ),
                  const SizedBox(height: 6),
                  if (authListen.handleStatus == HandleStatus.taken)
                    const Text('இந்த ஹேண்டில் ஏற்கனவே உள்ளது (Already taken)',
                        style: TextStyle(color: Colors.red, fontSize: 12))
                  else if (authListen.handleStatus == HandleStatus.available)
                    const Text('இந்த ஹேண்டில் கிடைக்கிறது (Available)',
                        style: TextStyle(color: Colors.green, fontSize: 12)),
                  if (authListen.errorMessage != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(authListen.errorMessage!,
                          style: const TextStyle(color: Colors.red, fontSize: 12)),
                    ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: authListen.isLoading ? null : () => Navigator.of(dialogCtx).pop(),
                  child: const Text('ரத்து'),
                ),
                ElevatedButton(
                  onPressed: authListen.isLoading ||
                          authListen.handleStatus == HandleStatus.taken ||
                          authListen.handleStatus == HandleStatus.invalid
                      ? null
                      : () async {
                          final val = controller.text.trim().replaceAll('@', '');
                          if (val.isEmpty) return;
                          if (val.toLowerCase() == currentHandle.toLowerCase()) {
                            Navigator.of(dialogCtx).pop();
                            return;
                          }
                          final ok = await auth.renameHandle(val);
                          if (ok && dialogCtx.mounted) {
                            Navigator.of(dialogCtx).pop();
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text('உங்கள் ஹேண்டில் @$val என மாற்றப்பட்டது!')),
                              );
                            }
                          }
                        },
                  child: const Text('சேமி (Save)'),
                ),
              ],
            );
          },
        );
      },
    );
    controller.dispose();
  }

  /// Opens the True Permanent Account Deletion dialog with confirmation, Leader transfer option & status tracking (Phase 10)
  static Future<void> showPermanentDeleteDialog(BuildContext context) async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final teamProv = Provider.of<TeamProvider>(context, listen: false);
    final taskProv = Provider.of<TaskProvider>(context, listen: false);

    final isLeader = auth.userProfile?.isLeader == true;
    if (isLeader && teamProv.team == null) {
      await teamProv.ensureAndLoadLeaderTeam();
    }
    if (!context.mounted) return;

    final eligibleMembers = isLeader ? teamProv.members : const [];
    String? selectedTransferUserId;
    final confirmController = TextEditingController();
    String? deletionFailureMessage;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            final authListen = Provider.of<AuthProvider>(ctx);

            return AlertDialog(
              title: const Row(
                children: [
                  Icon(Icons.warning_amber_rounded, color: Colors.red),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'கணக்கை நிரந்தரமாக நீக்கவா?\n(Permanent Delete)',
                      style: TextStyle(fontSize: 17, color: Colors.red, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.red.shade50,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.red.shade200),
                      ),
                      child: const Text(
                        'எச்சரிக்கை: இந்தச் செயலை ஒருபோதும் திரும்பப் பெற முடியாது (Cannot be undone)!\n'
                        '• உங்கள் Auth கணக்கு, சுயவிவரம், தனித்துவ @handle, இணைப்புகள், மற்றும் பதிவேற்றிய கோப்புகள் அனைத்தும் நிரந்தரமாக நீக்கப்படும்.\n'
                        '• இதே மின்னஞ்சலில் மீண்டும் பதிவு செய்தால் முற்றிலும் புதிய கணக்காகவே தொடங்கும்.',
                        style: TextStyle(fontSize: 12, color: Colors.black87, height: 1.4),
                      ),
                    ),
                    if (isLeader && eligibleMembers.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      const Text(
                        'அணித் தலைமை மாற்றம் (Optional Ownership Transfer):',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'தகுதியான உறுப்பினருக்கு அணியின் தலைமையை மாற்றலாம், அல்லது அணியை Archive செய்யலாம்.',
                        style: TextStyle(fontSize: 11, color: Colors.grey),
                      ),
                      const SizedBox(height: 6),
                      DropdownButtonFormField<String?>(
                        value: selectedTransferUserId,
                        isExpanded: true,
                        decoration: InputDecoration(
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        ),
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text('அணியை Archive செய் (Transfer வேண்டாம்)'),
                          ),
                          ...eligibleMembers.map((m) => DropdownMenuItem<String?>(
                                value: m.memberId,
                                child: Text('${m.fullName} (@${m.handle})'),
                              )),
                        ],
                        onChanged: (val) => setDialogState(() => selectedTransferUserId = val),
                      ),
                    ],
                    const SizedBox(height: 14),
                    const Text(
                      'உறுதிப்படுத்த கீழே "DELETE" எனத் தட்டச்சு செய்யவும்:',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: confirmController,
                      textCapitalization: TextCapitalization.characters,
                      decoration: InputDecoration(
                        hintText: 'DELETE',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      onChanged: (_) => setDialogState(() {}),
                    ),
                    if (deletionFailureMessage != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.red.shade50,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          deletionFailureMessage!,
                          style: TextStyle(color: Colors.red.shade900, fontSize: 12),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: authListen.isLoading ? null : () => Navigator.of(dialogCtx).pop(),
                  child: const Text('ரத்து'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.red.shade700),
                  onPressed: authListen.isLoading || confirmController.text.trim().toUpperCase() != 'DELETE'
                      ? null
                      : () async {
                          teamProv.unsubscribeRealtime();
                          taskProv.unsubscribeRealtime();

                          final res = await auth.permanentlyDeleteAccount(
                            confirmText: confirmController.text.trim(),
                            transferToUserId: selectedTransferUserId,
                          );

                          if (!dialogCtx.mounted) return;
                          if (res['success'] == true && res['status'] == 'completed') {
                            Navigator.of(dialogCtx).pop();
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('உங்கள் கணக்கு மற்றும் தரவுகள் அனைத்தும் நிரந்தரமாக நீக்கப்பட்டன.'),
                                  backgroundColor: Colors.green,
                                ),
                              );
                              Navigator.of(context).pushAndRemoveUntil(
                                MaterialPageRoute(builder: (_) => const SignInScreen()),
                                (route) => false,
                              );
                            }
                          } else {
                            setDialogState(() {
                              deletionFailureMessage =
                                  'நீக்கம் முழுமையடையவில்லை: ${res['error'] ?? 'Server error'}. மீண்டும் முயற்சி செய்யவும் (Retry).';
                            });
                          }
                        },
                  child: authListen.isLoading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : Text(
                          deletionFailureMessage != null ? 'மீண்டும் முயற்சி செய் (Retry)' : 'நிரந்தரமாக நீக்கு',
                          style: const TextStyle(color: Colors.white),
                        ),
                ),
              ],
            );
          },
        );
      },
    );

    confirmController.dispose();
  }
}
