import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/party_themes.dart';
import '../../../core/localization/app_localizations.dart';
import '../../providers/auth_provider.dart';
import '../../providers/theme_provider.dart';
import '../../widgets/disclaimer_banner.dart';
import '../leader/leader_dashboard_screen.dart';
import '../member/member_home_screen.dart';
import 'otp_verification_screen.dart';

class SignUpScreen extends StatefulWidget {
  final bool skipEmailOtp;

  const SignUpScreen({super.key, this.skipEmailOtp = false});

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  int _currentStep = 0; // 0: Party & Role, 1: Email & OTP, 2: Profile Details
  
  // Form controllers
  final _emailController = TextEditingController();
  final _handleController = TextEditingController();
  final _fullNameController = TextEditingController();
  final _districtController = TextEditingController();
  final _constituencyController = TextEditingController();
  final _wardController = TextEditingController();
  final _partyPositionController = TextEditingController();
  final _phoneController = TextEditingController();
  final _addressController = TextEditingController();
  final _instagramController = TextEditingController();
  final _facebookController = TextEditingController();
  final _youtubeController = TextEditingController();
  final _xController = TextEditingController();

  bool _consentLeader = true;
  bool _showPublicProfile = false;
  bool _dpdpConsent = false;
  final _formKey = GlobalKey<FormState>();

  @override
  void initState() {
    super.initState();
    final auth = Provider.of<AuthProvider>(context, listen: false);
    // Default to TVK without notifying during build
    auth.setSelectedParty('TVK', 'TVK', notify: false);
    auth.clearError(notify: false);
  }

  @override
  void dispose() {
    _emailController.dispose();
    _handleController.dispose();
    _fullNameController.dispose();
    _districtController.dispose();
    _constituencyController.dispose();
    _wardController.dispose();
    _partyPositionController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    _instagramController.dispose();
    _facebookController.dispose();
    _youtubeController.dispose();
    _xController.dispose();
    super.dispose();
  }

  void _proceedToEmail() {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (auth.selectedPartyCode == null) return;
    auth.clearError(notify: false);
    setState(() {
      // Default public profile: ON for Leaders, OFF for Members
      _showPublicProfile = (auth.selectedRole == 'leader');
      _currentStep = widget.skipEmailOtp ? 2 : 1;
    });
  }

  void _navigateToDashboard(AuthProvider auth, ThemeProvider themeProvider) {
    final code = auth.userProfile?.partyCode ?? auth.selectedPartyCode ?? 'TVK';
    themeProvider.setPartyCode(code);

    if (auth.userProfile?.isLeader == true) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LeaderDashboardScreen()),
        (route) => false,
      );
    } else {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const MemberHomeScreen()),
        (route) => false,
      );
    }
  }

  void _sendOtp() async {
    final email = _emailController.text.trim();
    if (email.isEmpty || !email.contains('@') || !email.contains('.')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('சரியான மின்னஞ்சல் முகவரியை உள்ளிடவும்')),
      );
      return;
    }

    final auth = Provider.of<AuthProvider>(context, listen: false);
    final success = await auth.sendOtp(email: email, isSignUp: true);

    if (success && mounted) {
      // Open OTP Verification
      final verified = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => OtpVerificationScreen(
            email: email,
            isSignUp: true,
          ),
        ),
      );

      if (verified == true && mounted) {
        // If this email already completed profile earlier, keep permanent party and go to dashboard
        if (auth.userProfile != null) {
          final themeProvider = Provider.of<ThemeProvider>(context, listen: false);
          _navigateToDashboard(auth, themeProvider);
          return;
        }
        setState(() {
          _currentStep = 2; // Move to Profile Details
        });
      }
    }
  }

  void _completeRegistration() async {
    if (!_formKey.currentState!.validate()) return;
    if (!_dpdpConsent) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('DPDP விதிமுறைகளுக்கு சம்மதிக்க வேண்டும்')),
      );
      return;
    }

    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (auth.handleStatus == HandleStatus.taken || auth.handleStatus == HandleStatus.invalid) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('சரியான தனித்துவ பயனர் பெயரை உள்ளிடவும்')),
      );
      return;
    }

    final socialLinks = {
      'instagram': _instagramController.text.trim(),
      'facebook': _facebookController.text.trim(),
      'youtube': _youtubeController.text.trim(),
      'x': _xController.text.trim(),
    };

    final success = await auth.completeProfile(
      handle: _handleController.text.trim(),
      fullName: _fullNameController.text.trim(),
      district: _districtController.text.trim(),
      constituency: _constituencyController.text.trim(),
      ward: _wardController.text.trim(),
      partyPosition: _partyPositionController.text.trim(),
      phone: _phoneController.text.trim().isNotEmpty ? _phoneController.text.trim() : null,
      address: _addressController.text.trim().isNotEmpty ? _addressController.text.trim() : null,
      socialLinks: socialLinks,
      consentLeaderView: _consentLeader,
      showPublicProfile: _showPublicProfile,
    );

    if (success && mounted) {
      final themeProvider = Provider.of<ThemeProvider>(context, listen: false);
      _navigateToDashboard(auth, themeProvider);
    } else if (!success && mounted && auth.errorMessage != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(auth.errorMessage!), backgroundColor: Colors.red.shade700),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final auth = Provider.of<AuthProvider>(context);
    final themeProvider = Provider.of<ThemeProvider>(context);
    final partyTheme = themeProvider.currentPartyTheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(loc.text('signup_title')),
        elevation: 0,
      ),
      body: SafeArea(
        child: Column(
          children: [
            const DisclaimerBanner(),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20.0),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Step Indicator
                      Row(
                        children: [
                          _buildStepCircle(1, 'கட்சி & பொறுப்பு', _currentStep >= 0),
                          _buildStepLine(_currentStep >= 1),
                          _buildStepCircle(2, 'மின்னஞ்சல் OTP', _currentStep >= 1),
                          _buildStepLine(_currentStep >= 2),
                          _buildStepCircle(3, 'சுயவிவரம்', _currentStep >= 2),
                        ],
                      ),
                      const SizedBox(height: 28),

                      // STEP 0: Party & Role Selection
                      if (_currentStep == 0) ...[
                        Text(
                          loc.text('choose_party'),
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.red.shade50,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.red.shade200),
                          ),
                          child: Text(
                            loc.text('party_permanent_warning'),
                            style: TextStyle(fontSize: 12, color: Colors.red.shade900, fontWeight: FontWeight.w600),
                          ),
                        ),
                        const SizedBox(height: 16),
                        ...PartyThemes.parties.values.map((p) => _buildPartyChoiceCard(p, auth, themeProvider)),
                        const SizedBox(height: 24),

                        Text(
                          loc.text('choose_role'),
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: _buildRoleCard(
                                role: 'leader',
                                labelTa: loc.text('role_leader'),
                                icon: Icons.shield_rounded,
                                isSelected: auth.selectedRole == 'leader',
                                onSelect: () => auth.setSelectedRole('leader'),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _buildRoleCard(
                                role: 'member',
                                labelTa: loc.text('role_member'),
                                icon: Icons.group_rounded,
                                isSelected: auth.selectedRole == 'member',
                                onSelect: () => auth.setSelectedRole('member'),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 32),
                        SizedBox(
                          width: double.infinity,
                          height: 50,
                          child: ElevatedButton(
                            onPressed: _proceedToEmail,
                            child: Text(loc.text('continue_btn')),
                          ),
                        ),
                      ],

                      // STEP 1: Email & OTP Initiation
                      if (_currentStep == 1) ...[
                        Text(
                          loc.text('enter_email'),
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _emailController,
                          keyboardType: TextInputType.emailAddress,
                          decoration: InputDecoration(
                            hintText: 'user@example.com',
                            prefixIcon: const Icon(Icons.email_outlined),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                        if (auth.errorMessage != null) ...[
                          const SizedBox(height: 16),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.red.shade50,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: Colors.red.shade200),
                            ),
                            child: Text(
                              auth.errorMessage!,
                              style: TextStyle(color: Colors.red.shade800, fontSize: 13),
                            ),
                          ),
                        ],
                        const SizedBox(height: 24),
                        SizedBox(
                          width: double.infinity,
                          height: 50,
                          child: ElevatedButton(
                            onPressed: auth.isLoading ? null : _sendOtp,
                            child: auth.isLoading
                                ? const CircularProgressIndicator(color: Colors.white)
                                : Text(loc.text('send_otp')),
                          ),
                        ),
                      ],

                      // STEP 2: Profile Setup (Handle Live Check & Contact Details)
                      if (_currentStep == 2) ...[
                        Text(
                          'சுயவிவரப் பதிவு (${auth.selectedRole == 'leader' ? 'அணித் தலைவர்' : 'கள உறுப்பினர்'})',
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 16),

                        // Unique Handle Live Check
                        Text(
                          loc.text('handle_label'),
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                        ),
                        const SizedBox(height: 6),
                        TextFormField(
                          controller: _handleController,
                          onChanged: (val) => auth.checkHandleLive(val),
                          decoration: InputDecoration(
                            prefixText: '@',
                            hintText: loc.text('handle_hint'),
                            suffixIcon: _buildHandleStatusIcon(auth.handleStatus),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          validator: (v) {
                            if (v == null || v.trim().isEmpty) return 'பயனர் பெயர் தேவை';
                            return null;
                          },
                        ),
                        _buildHandleStatusText(auth.handleStatus, loc),
                        const SizedBox(height: 16),

                        // Full Name
                        Text(loc.text('full_name'), style: const TextStyle(fontWeight: FontWeight.bold)),
                        const SizedBox(height: 6),
                        TextFormField(
                          controller: _fullNameController,
                          decoration: InputDecoration(
                            hintText: 'எ.கா: கார்த்திகேயன்',
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          validator: (v) => (v == null || v.trim().isEmpty) ? 'பெயர் தேவை' : null,
                        ),
                        const SizedBox(height: 16),

                        // District & Constituency & Ward
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(loc.text('district'), style: const TextStyle(fontWeight: FontWeight.bold)),
                                  const SizedBox(height: 6),
                                  TextFormField(
                                    controller: _districtController,
                                    decoration: InputDecoration(
                                      hintText: 'சென்னை',
                                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                                    ),
                                    validator: (v) => (v == null || v.trim().isEmpty) ? 'தேவை' : null,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(loc.text('constituency'), style: const TextStyle(fontWeight: FontWeight.bold)),
                                  const SizedBox(height: 6),
                                  TextFormField(
                                    controller: _constituencyController,
                                    decoration: InputDecoration(
                                      hintText: 'வேளச்சேரி',
                                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                                    ),
                                    validator: (v) => (v == null || v.trim().isEmpty) ? 'தேவை' : null,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),

                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(loc.text('ward'), style: const TextStyle(fontWeight: FontWeight.bold)),
                                  const SizedBox(height: 6),
                                  TextFormField(
                                    controller: _wardController,
                                    decoration: InputDecoration(
                                      hintText: 'வார்டு 175',
                                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                                    ),
                                    validator: (v) => (v == null || v.trim().isEmpty) ? 'தேவை' : null,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(loc.text('party_position'), style: const TextStyle(fontWeight: FontWeight.bold)),
                                  const SizedBox(height: 6),
                                  TextFormField(
                                    controller: _partyPositionController,
                                    decoration: InputDecoration(
                                      hintText: 'இளைஞரணி துணை அமைப்பாளர்',
                                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                                    ),
                                    validator: (v) => (v == null || v.trim().isEmpty) ? 'தேவை' : null,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),

                        // Private Fields (Phone & Address)
                        Text(loc.text('phone_optional'), style: const TextStyle(fontWeight: FontWeight.bold)),
                        const SizedBox(height: 6),
                        TextFormField(
                          controller: _phoneController,
                          keyboardType: TextInputType.phone,
                          decoration: InputDecoration(
                            hintText: '9876543210',
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                        const SizedBox(height: 16),

                        Text(loc.text('address'), style: const TextStyle(fontWeight: FontWeight.bold)),
                        const SizedBox(height: 6),
                        TextFormField(
                          controller: _addressController,
                          maxLines: 2,
                          decoration: InputDecoration(
                            hintText: 'வீட்டு முகவரி',
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                        const SizedBox(height: 20),

                        // DPDP and Consent Checkboxes
                        CheckboxListTile(
                          value: _consentLeader,
                          onChanged: (val) => setState(() => _consentLeader = val ?? true),
                          title: Text(loc.text('consent_leader'), style: const TextStyle(fontSize: 13)),
                          controlAffinity: ListTileControlAffinity.leading,
                          contentPadding: EdgeInsets.zero,
                        ),
                        CheckboxListTile(
                          value: _showPublicProfile,
                          onChanged: (val) => setState(() => _showPublicProfile = val ?? false),
                          title: Text(loc.text('show_public_profile'), style: const TextStyle(fontSize: 13)),
                          controlAffinity: ListTileControlAffinity.leading,
                          contentPadding: EdgeInsets.zero,
                        ),
                        CheckboxListTile(
                          value: _dpdpConsent,
                          onChanged: (val) => setState(() => _dpdpConsent = val ?? false),
                          title: Text(loc.text('dpdp_consent'), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                          controlAffinity: ListTileControlAffinity.leading,
                          contentPadding: EdgeInsets.zero,
                        ),

                        const SizedBox(height: 28),
                        SizedBox(
                          width: double.infinity,
                          height: 52,
                          child: ElevatedButton(
                            onPressed: auth.isLoading ? null : _completeRegistration,
                            child: auth.isLoading
                                ? const CircularProgressIndicator(color: Colors.white)
                                : Text(loc.text('save')),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStepCircle(int step, String label, bool isActive) {
    return Column(
      children: [
        CircleAvatar(
          radius: 14,
          backgroundColor: isActive ? Theme.of(context).primaryColor : Colors.grey.shade300,
          child: Text(
            '$step',
            style: TextStyle(color: isActive ? Colors.white : Colors.grey.shade700, fontSize: 12),
          ),
        ),
        const SizedBox(height: 4),
        Text(label, style: const TextStyle(fontSize: 10)),
      ],
    );
  }

  Widget _buildStepLine(bool isActive) {
    return Expanded(
      child: Container(
        height: 2,
        color: isActive ? Theme.of(context).primaryColor : Colors.grey.shade300,
        margin: const EdgeInsets.only(bottom: 16),
      ),
    );
  }

  Widget _buildPartyChoiceCard(PartyThemeData p, AuthProvider auth, ThemeProvider themeProvider) {
    final isSelected = auth.selectedPartyCode == p.code;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: isSelected ? p.primaryColor : Colors.grey.shade200,
          width: isSelected ? 2.2 : 1.0,
        ),
      ),
      child: ListTile(
        onTap: () {
          auth.setSelectedParty(p.code, p.code);
          themeProvider.setPartyCode(p.code);
        },
        leading: CircleAvatar(
          backgroundColor: p.primaryColor,
          radius: 16,
          child: Text(p.code.substring(0, 1), style: const TextStyle(color: Colors.white, fontSize: 12)),
        ),
        title: Text(p.nameTa, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
        subtitle: Text(p.nameEn, style: const TextStyle(fontSize: 12)),
        trailing: isSelected
            ? Icon(Icons.check_circle, color: p.primaryColor)
            : const Icon(Icons.circle_outlined, color: Colors.grey),
      ),
    );
  }

  Widget _buildRoleCard({
    required String role,
    required String labelTa,
    required IconData icon,
    required bool isSelected,
    required VoidCallback onSelect,
  }) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onSelect,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
        decoration: BoxDecoration(
          color: isSelected ? theme.primaryColor.withOpacity(0.08) : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? theme.primaryColor : Colors.grey.shade300,
            width: isSelected ? 2.0 : 1.0,
          ),
        ),
        child: Column(
          children: [
            Icon(icon, size: 32, color: isSelected ? theme.primaryColor : Colors.grey.shade600),
            const SizedBox(height: 8),
            Text(
              labelTa,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
                color: isSelected ? theme.primaryColor : Colors.black87,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget? _buildHandleStatusIcon(HandleStatus status) {
    switch (status) {
      case HandleStatus.checking:
        return const Padding(
          padding: EdgeInsets.all(12.0),
          child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
        );
      case HandleStatus.available:
        return const Icon(Icons.check_circle, color: Colors.green);
      case HandleStatus.taken:
      case HandleStatus.invalid:
        return const Icon(Icons.cancel, color: Colors.red);
      default:
        return null;
    }
  }

  Widget _buildHandleStatusText(HandleStatus status, AppLocalizations loc) {
    if (status == HandleStatus.taken) {
      return Padding(
        padding: const EdgeInsets.only(top: 4.0, left: 4.0),
        child: Text(
          loc.text('handle_exists'),
          style: const TextStyle(color: Colors.red, fontSize: 12, fontWeight: FontWeight.w600),
        ),
      );
    }
    if (status == HandleStatus.available) {
      return Padding(
        padding: const EdgeInsets.only(top: 4.0, left: 4.0),
        child: Text(
          loc.text('handle_available'),
          style: const TextStyle(color: Colors.green, fontSize: 12, fontWeight: FontWeight.w600),
        ),
      );
    }
    return const SizedBox.shrink();
  }
}
