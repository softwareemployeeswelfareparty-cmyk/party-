class LinkValidationResult {
  final bool isValid;
  final String? errorMessageEn;
  final String? errorMessageTa;
  final String? sanitizedUrl;

  const LinkValidationResult({
    required this.isValid,
    this.errorMessageEn,
    this.errorMessageTa,
    this.sanitizedUrl,
  });

  static const LinkValidationResult success = LinkValidationResult(isValid: true);
}

class LinkValidator {
  // Known URL shorteners that must be blocked
  static const Set<String> blockedShorteners = {
    'bit.ly', 'tinyurl.com', 't.co', 'goo.gl', 'ow.ly', 'is.gd', 'buff.ly',
    'adf.ly', 'bit.do', 'shorturl.at', 'cutt.ly', 'rb.gy', 'linktr.ee'
  };

  /// Validates a social media post link for the specified platform
  static LinkValidationResult validateLink(String rawUrl, String platform) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) {
      return const LinkValidationResult(
        isValid: false,
        errorMessageEn: 'Please enter a valid post link',
        errorMessageTa: 'தயவுசெய்து சரியான பதிவு இணைப்பை உள்ளிடவும்',
      );
    }

    // Ensure valid URI structure
    Uri? uri;
    try {
      uri = Uri.parse(trimmed.startsWith('http://') || trimmed.startsWith('https://') 
          ? trimmed 
          : 'https://$trimmed');
    } catch (_) {
      return const LinkValidationResult(
        isValid: false,
        errorMessageEn: 'Malformed URL. Please check the link format.',
        errorMessageTa: 'தவறான இணைய முகவரி. இணைப்பை சரிபார்க்கவும்.',
      );
    }

    final host = uri.host.toLowerCase().replaceAll('www.', '');

    // Check URL Shortener blocking
    if (blockedShorteners.contains(host)) {
      return const LinkValidationResult(
        isValid: false,
        errorMessageEn: 'Shortened links (bit.ly, etc.) are strictly prohibited. Submit direct platform link.',
        errorMessageTa: 'சுருக்கப்பட்ட இணைப்புகள் (bit.ly போன்றவை) அனுமதிக்கப்படாது. நேரடி இணைப்பை உள்ளிடவும்.',
      );
    }

    switch (platform.toLowerCase()) {
      case 'instagram':
        if (host != 'instagram.com') {
          return const LinkValidationResult(
            isValid: false,
            errorMessageEn: 'Link must be from instagram.com',
            errorMessageTa: 'இணைப்பு instagram.com தளத்திலிருந்து மட்டுமே இருக்க வேண்டும்',
          );
        }
        // Must contain /p/, /reel/, or /tv/
        if (!uri.path.contains('/p/') && !uri.path.contains('/reel/') && !uri.path.contains('/tv/')) {
          return const LinkValidationResult(
            isValid: false,
            errorMessageEn: 'Link must be a specific Instagram Post or Reel URL (e.g. instagram.com/p/... or /reel/...)',
            errorMessageTa: 'இணைப்பு குறிப்பிட்ட Instagram Post அல்லது Reel முகவரியாக இருக்க வேண்டும்',
          );
        }
        break;

      case 'facebook':
        if (host != 'facebook.com' && host != 'fb.watch' && host != 'm.facebook.com') {
          return const LinkValidationResult(
            isValid: false,
            errorMessageEn: 'Link must be from facebook.com or fb.watch',
            errorMessageTa: 'இணைப்பு facebook.com அல்லது fb.watch தளத்திலிருந்து இருக்க வேண்டும்',
          );
        }
        if (uri.path.length <= 1) {
          return const LinkValidationResult(
            isValid: false,
            errorMessageEn: 'Invalid Facebook link. Must point to a specific post or video.',
            errorMessageTa: 'தவறான Facebook இணைப்பு. குறிப்பிட்ட பதிவை சுட்ட வேண்டும்.',
          );
        }
        break;

      case 'youtube':
        if (host != 'youtube.com' && host != 'youtu.be' && host != 'm.youtube.com') {
          return const LinkValidationResult(
            isValid: false,
            errorMessageEn: 'Link must be from youtube.com or youtu.be',
            errorMessageTa: 'இணைப்பு youtube.com அல்லது youtu.be தளத்திலிருந்து இருக்க வேண்டும்',
          );
        }
        if (host == 'youtu.be' && uri.path.length <= 1) {
          return const LinkValidationResult(
            isValid: false,
            errorMessageEn: 'Invalid YouTube short URL.',
            errorMessageTa: 'தவறான YouTube குறுகிய இணைப்பு.',
          );
        }
        if (host.contains('youtube.com') && 
            !uri.path.contains('/watch') && 
            !uri.path.contains('/shorts') && 
            !uri.path.contains('/live')) {
          return const LinkValidationResult(
            isValid: false,
            errorMessageEn: 'Link must be a YouTube video, Short, or Live URL.',
            errorMessageTa: 'இணைப்பு YouTube video அல்லது Shorts முகவரியாக இருக்க வேண்டும்.',
          );
        }
        break;

      case 'x':
      case 'twitter':
        if (host != 'x.com' && host != 'twitter.com') {
          return const LinkValidationResult(
            isValid: false,
            errorMessageEn: 'Link must be from x.com or twitter.com',
            errorMessageTa: 'இணைப்பு x.com அல்லது twitter.com தளத்திலிருந்து இருக்க வேண்டும்',
          );
        }
        if (!uri.path.contains('/status/')) {
          return const LinkValidationResult(
            isValid: false,
            errorMessageEn: 'Link must point to a specific tweet/post (must contain /status/)',
            errorMessageTa: 'இணைப்பு குறிப்பிட்ட பதிவு முகவரியாக இருக்க வேண்டும் (/status/)',
          );
        }
        break;

      case 'whatsapp':
        // WhatsApp Status is checked via trust-based tick, no link required
        break;

      default:
        return const LinkValidationResult(
          isValid: false,
          errorMessageEn: 'Unknown social platform',
          errorMessageTa: 'அறியப்படாத தளம்',
        );
    }

    return LinkValidationResult(
      isValid: true,
      sanitizedUrl: uri.toString(),
    );
  }
}
