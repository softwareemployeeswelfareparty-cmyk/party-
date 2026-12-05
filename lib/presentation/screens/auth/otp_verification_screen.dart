import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/services/notification_service.dart';
import '../../../core/services/supabase_service.dart';
import '../../providers/auth_provider.dart';
import '../../providers/theme_provider.dart';
import '../common/deep_link_task_resolver_screen.dart';
import '../leader/leader_dashboard_screen.dart';
import '../member/member_home_screen.dart';
import 'signup_screen.dart';

class OtpVerificationScreen extends StatefulWidget {
  final String email;
  final bool isSignUp;

  const OtpVerificationScreen({
    super.key,
    required this.email,
    required this.isSignUp,
  });

  @override
  State<OtpVerificationScreen> createState() => _OtpVerificationScreenState();
}

class _OtpVerificationScreenState extends State<OtpVerificationScreen> {
  int _digitCount = 8; // Default to 8 digits as requested, toggleable to 6
  late List<TextEditingController> _controllers;
  late List<FocusNode> _focusNodes;

  @override
  void initState() {
    super.initState();
    _initControllers(_digitCount);
  }

  void _initControllers(int count) {
    _controllers = List.generate(count, (_) => TextEditingController());
    _focusNodes = List.generate(count, (_) => FocusNode());
  }

  void _disposeControllers() {
    for (var c in _controllers) {
      c.dispose();
    }
    for (var f in _focusNodes) {
      f.dispose();
    }
  }

  @override
  void dispose() {
    _disposeControllers();
    super.dispose();
  }

  void _switchDigitCount(int count) {
    if (_digitCount == count) return;
    setState(() {
      _disposeControllers();
      _digitCount = count;
      _initControllers(count);
    });
  }

  String get _otpCode => _controllers.map((c) => c.text.trim()).join();

  void _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim().replaceAll(RegExp(r'\D'), '') ?? '';
    if (text.length == 6 || text.length == 8) {
      if (text.length != _digitCount) {
        _switchDigitCount(text.length);
      }
      for (int i = 0; i < text.length; i++) {
        _controllers[i].text = text[i];
      }
      _verify();
    } else if (text.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('நகலெடுக்கப்பட்ட குறியீடு 6 அல்லது 8 இலக்கமாக இருக்க வேண்டும்: $text')),
      );
    }
  }

  void _verify() async {
    final code = _otpCode;
    if (code.length != _digitCount) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$_digitCount-இலக்க OTP குறியீட்டை முழுமையாக உள்ளிடவும்')),
      );
      return;
    }

    final auth = Provider.of<AuthProvider>(context, listen: false);
    final success = await auth.verifyOtp(code);

    if (success && mounted) {
      if (auth.profileLoadStatus == ProfileLoadStatus.error) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('சுயவிவரத்தை ஏற்ற முடியவில்லை. மீண்டும் முயற்சிக்கவும்.'),
            action: SnackBarAction(
              label: 'Retry',
              onPressed: () => auth.loadCurrentUserProfile(),
            ),
          ),
        );
        return;
      }

      if (widget.isSignUp) {
        // Return true to SignUpScreen to complete profile
        Navigator.of(context).pop(true);
      } else if (auth.userProfile == null) {
        // Email verified, but profile hasn't been created yet -> finish registration
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const SignUpScreen(skipEmailOtp: true)),
        );
      } else {
        // Load saved party theme automatically and navigate to dashboard
        final themeProvider = Provider.of<ThemeProvider>(context, listen: false);
        if (auth.userProfile?.partyCode != null) {
          themeProvider.setPartyCode(auth.userProfile!.partyCode!);
        }

        final pendingToken = NotificationService.instance.pendingTaskToken;
        NotificationService.instance.pendingTaskToken = null;

        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(
            builder: (_) => auth.userProfile!.isLeader ? const LeaderDashboardScreen() : const MemberHomeScreen(),
          ),
          (route) => false,
        );

        if (pendingToken != null && pendingToken.isNotEmpty) {
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => DeepLinkTaskResolverScreen(token: pendingToken)),
          );
        }
      }
    }
  }

  void _resend() async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (!auth.canResendOtp) return;

    await auth.sendOtp(
      email: widget.email,
      isSignUp: widget.isSignUp,
    );
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final auth = Provider.of<AuthProvider>(context);
    final themeProvider = Provider.of<ThemeProvider>(context);
    final partyTheme = themeProvider.currentPartyTheme;

    final boxWidth = _digitCount == 8 ? 35.0 : 44.0;
    final boxHeight = _digitCount == 8 ? 50.0 : 56.0;
    final fontSize = _digitCount == 8 ? 19.0 : 22.0;

    return Scaffold(
      appBar: AppBar(
        title: Text(loc.text('verify_and_continue')),
        elevation: 0,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 20.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 68,
                height: 68,
                decoration: BoxDecoration(
                  color: partyTheme.primaryColor.withOpacity(0.08),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.mark_email_read_rounded, size: 38, color: partyTheme.primaryColor),
              ),
              const SizedBox(height: 16),
              Text(
                loc.text('otp_sent_to'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 14, color: Colors.grey),
              ),
              const SizedBox(height: 4),
              Text(
                widget.email,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 20),

              // 6-digit or 8-digit selector toggle
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: Colors.grey.shade200,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildToggleButton(
                      label: '8 இலக்கங்கள் (8 Digits)',
                      isSelected: _digitCount == 8,
                      onTap: () => _switchDigitCount(8),
                      activeColor: partyTheme.primaryColor,
                    ),
                    const SizedBox(width: 4),
                    _buildToggleButton(
                      label: '6 இலக்கங்கள் (6 Digits)',
                      isSelected: _digitCount == 6,
                      onTap: () => _switchDigitCount(6),
                      activeColor: partyTheme.primaryColor,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // OTP Digit Inputs
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(_digitCount, (index) {
                  return Container(
                    margin: const EdgeInsets.symmetric(horizontal: 2.5),
                    width: boxWidth,
                    height: boxHeight,
                    child: TextField(
                      controller: _controllers[index],
                      focusNode: _focusNodes[index],
                      keyboardType: TextInputType.number,
                      textAlign: TextAlign.center,
                      maxLength: 1,
                      style: TextStyle(fontSize: fontSize, fontWeight: FontWeight.bold),
                      decoration: InputDecoration(
                        counterText: '',
                        contentPadding: EdgeInsets.zero,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide(color: partyTheme.primaryColor, width: 2),
                        ),
                      ),
                      onChanged: (val) {
                        if (val.isNotEmpty && index < _digitCount - 1) {
                          _focusNodes[index + 1].requestFocus();
                        } else if (val.isEmpty && index > 0) {
                          _focusNodes[index - 1].requestFocus();
                        }
                        if (_otpCode.length == _digitCount) {
                          _verify();
                        }
                      },
                    ),
                  );
                }),
              ),
              const SizedBox(height: 12),

              // Paste from Clipboard Button
              TextButton.icon(
                onPressed: _pasteFromClipboard,
                icon: const Icon(Icons.paste_rounded, size: 16),
                label: const Text('நகலெடுத்த குறியீட்டை ஒட்டுக (Paste OTP)', style: TextStyle(fontSize: 13)),
              ),
              const SizedBox(height: 12),

              // Expiry Note
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.timer_outlined, size: 16, color: Colors.grey.shade700),
                    const SizedBox(width: 6),
                    Text(
                      'காலாவதி: 10 நிமிடங்கள் (10 min expiry)',
                      style: TextStyle(fontSize: 12, color: Colors.grey.shade800),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              if (auth.errorMessage != null)
                Container(
                  padding: const EdgeInsets.all(12),
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: Colors.red.shade50,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.red.shade200),
                  ),
                  child: Text(
                    auth.errorMessage!,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.red.shade800, fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ),

              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  onPressed: auth.isLoading ? null : _verify,
                  child: auth.isLoading
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                      : Text(loc.text('verify_and_continue')),
                ),
              ),
              const SizedBox(height: 16),

              // Resend Cooldown Timer
              TextButton(
                onPressed: auth.canResendOtp ? _resend : null,
                child: Text(
                  auth.canResendOtp
                      ? loc.text('resend_otp')
                      : '${loc.text('resend_in_seconds')}${auth.resendCooldownSeconds}s',
                  style: TextStyle(
                    color: auth.canResendOtp ? partyTheme.primaryColor : Colors.grey,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildToggleButton({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
    required Color activeColor,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected ? activeColor : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
            color: isSelected ? Colors.white : Colors.grey.shade800,
          ),
        ),
      ),
    );
  }
}
