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
  int _digitCount = 6; // Default 6 digits (matches standard Supabase Email OTP), toggleable to 8
  late List<TextEditingController> _controllers;
  late List<FocusNode> _focusNodes;
  String? _lastAttemptedCode;
  bool _isHandlingInput = false;

  @override
  void initState() {
    super.initState();
    _initControllers(_digitCount);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        Provider.of<AuthProvider>(context, listen: false).clearError(notify: true);
      }
    });
  }

  void _initControllers(int count) {
    _controllers = List.generate(count, (_) => TextEditingController());
    _focusNodes = List.generate(count, (idx) {
      return FocusNode(
        onKeyEvent: (node, event) {
          if (event is KeyDownEvent &&
              event.logicalKey == LogicalKeyboardKey.backspace &&
              _controllers[idx].text.isEmpty &&
              idx > 0) {
            _controllers[idx - 1].clear();
            _focusNodes[idx - 1].requestFocus();
            _lastAttemptedCode = null;
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
      );
    });
  }

  void _disposeList(List<TextEditingController> ctrls, List<FocusNode> nodes) {
    for (var c in ctrls) {
      c.dispose();
    }
    for (var f in nodes) {
      f.dispose();
    }
  }

  @override
  void dispose() {
    _disposeList(_controllers, _focusNodes);
    super.dispose();
  }

  void _switchDigitCount(int count) {
    if (_digitCount == count) return;
    final oldCtrls = _controllers;
    final oldNodes = _focusNodes;
    final existingDigits = _otpCode;

    Provider.of<AuthProvider>(context, listen: false).clearError(notify: false);
    setState(() {
      _digitCount = count;
      _lastAttemptedCode = null;
      _initControllers(count);
      for (int i = 0; i < existingDigits.length && i < count; i++) {
        _controllers[i].text = existingDigits[i];
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _disposeList(oldCtrls, oldNodes);
    });
  }

  String get _otpCode => _controllers.map((c) => c.text.trim()).join();

  void _fillFromText(String rawText) {
    final digits = rawText.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return;

    if (digits.length == 6 || digits.length == 8) {
      if (digits.length != _digitCount) {
        _switchDigitCount(digits.length);
      }
      _isHandlingInput = true;
      for (int i = 0; i < digits.length && i < _controllers.length; i++) {
        _controllers[i].text = digits[i];
      }
      _isHandlingInput = false;
      _lastAttemptedCode = null;
      _verify(isAuto: true);
    }
  }

  void _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim().replaceAll(RegExp(r'\D'), '') ?? '';
    if (text.length == 6 || text.length == 8) {
      _fillFromText(text);
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('நகலெடுக்கப்பட்ட குறியீடு 6 அல்லது 8 இலக்கமாக இருக்க வேண்டும்: $text')),
      );
    }
  }

  Future<void> _navigateAfterVerification(AuthProvider auth) async {
    if (!mounted) return;

    if (auth.profileLoadStatus == ProfileLoadStatus.error) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('சுயவிவரத்தை ஏற்ற முடியவில்லை. மீண்டும் முயற்சிக்கவும்.'),
          action: SnackBarAction(
            label: 'Retry',
            onPressed: () async {
              await auth.loadCurrentUserProfile();
              await _navigateAfterVerification(auth);
            },
          ),
        ),
      );
      return;
    }

    if (auth.profileLoadStatus == ProfileLoadStatus.revoked) {
      // Account permanently deleted / blocked: sign out & stay out
      return;
    }

    if (widget.isSignUp) {
      Navigator.of(context).pop(true);
    } else if (auth.userProfile == null) {
      // Email verified, but profile hasn't been created yet -> finish registration
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const SignUpScreen(skipEmailOtp: true)),
      );
    } else {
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

  void _verify({bool isAuto = false}) async {
    final code = _otpCode;
    if (code.length != _digitCount) {
      if (!isAuto) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$_digitCount-இலக்க OTP குறியீட்டை முழுமையாக உள்ளிடவும்')),
        );
      }
      return;
    }

    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (auth.isLoading) return;
    if (isAuto && _lastAttemptedCode == code) return;
    _lastAttemptedCode = code;

    FocusScope.of(context).unfocus();
    final success = await auth.verifyOtp(code);

    if (success && mounted) {
      await _navigateAfterVerification(auth);
    }
  }

  void _resend() async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (!auth.canResendOtp) return;

    _lastAttemptedCode = null;
    for (final c in _controllers) {
      c.clear();
    }
    _focusNodes.first.requestFocus();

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
              TextButton.icon(
                onPressed: () {
                  Provider.of<AuthProvider>(context, listen: false).clearError(notify: false);
                  Navigator.of(context).pop(false);
                },
                icon: const Icon(Icons.edit_outlined, size: 15),
                label: const Text('மின்னஞ்சலை மாற்று (Edit Email)', style: TextStyle(fontSize: 12)),
              ),
              const SizedBox(height: 10),

              // 6-digit or 8-digit selector toggle (6-digit first as Supabase standard)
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
                      label: '6 இலக்கங்கள் (6 Digits)',
                      isSelected: _digitCount == 6,
                      onTap: () => _switchDigitCount(6),
                      activeColor: partyTheme.primaryColor,
                    ),
                    const SizedBox(width: 4),
                    _buildToggleButton(
                      label: '8 இலக்கங்கள் (8 Digits)',
                      isSelected: _digitCount == 8,
                      onTap: () => _switchDigitCount(8),
                      activeColor: partyTheme.primaryColor,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // OTP Digit Inputs (supports editing any box + pasting full 6/8 digit code into any box)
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
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                      ],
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
                      onTap: () {
                        _controllers[index].selection = TextSelection(
                          baseOffset: 0,
                          extentOffset: _controllers[index].text.length,
                        );
                      },
                      onChanged: (val) {
                        if (_isHandlingInput) return;
                        final digits = val.replaceAll(RegExp(r'\D'), '');

                        // Handle paste or autofill directly into any box
                        if (digits.length >= 6) {
                          _fillFromText(digits);
                          return;
                        }

                        // Keep only the newest single digit in this box
                        if (digits.length > 1) {
                          _isHandlingInput = true;
                          final lastChar = digits[digits.length - 1];
                          _controllers[index].text = lastChar;
                          _controllers[index].selection = TextSelection.collapsed(offset: 1);
                          _isHandlingInput = false;
                        }

                        if (auth.errorMessage != null) {
                          auth.clearError(notify: true);
                        }
                        _lastAttemptedCode = null;

                        if (digits.isNotEmpty && index < _digitCount - 1) {
                          _focusNodes[index + 1].requestFocus();
                        } else if (digits.isEmpty && index > 0) {
                          _focusNodes[index - 1].requestFocus();
                        }
                        if (_otpCode.length == _digitCount) {
                          _verify(isAuto: true);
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
